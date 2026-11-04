defmodule Lagrange.Engine.Atlas do
  @moduledoc """
  One graph of the agent system, built by inspecting the code
  (`agents/FR-278`): stages, roles and their passes, what each reads and
  hands on, tools, the `map` step over the product's items, queues and each subject's resolved profile.
  `build/1` reads no database.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Atlas.Artifacts
  alias Lagrange.Engine.Pipeline
  alias Lagrange.Engine.Pipeline.Stage
  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Context
  alias Lagrange.Engine.Profiles.Defaults
  alias Lagrange.Engine.Profiles.Source
  alias Lagrange.Engine.Profiles.Subjects
  alias Lagrange.Engine.Prompt.Subject, as: PromptSubject
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Roles.OutputContract
  alias Lagrange.Engine.Roles.Base
  alias Lagrange.Engine.StageTools
  alias Lagrange.Engine.Grants

  @map_node %{id: "map", label: "Map", title: "Map", job: nil}

  defstruct plan: nil,
            stages: [],
            nodes: [],
            edges: [],
            flow: [],
            artifacts: [],
            findings: [],
            queues: []

  @type t :: %__MODULE__{
          plan: atom() | String.t() | nil,
          stages: [map()],
          nodes: [map()],
          edges: [map()],
          flow: [map()],
          artifacts: [map()],
          findings: [map()],
          queues: [map()]
        }

  @doc """
  The graph for `opts`:

    * `plan:` -- the plan whose profiles the nodes show (default `:pro`);
    * `context:` -- a `Profiles.Context` with the registry's layers
      (default: the shipped values for `plan`);
    * `pipeline:` -- the pipeline whose stages the graph draws (default
      `Lagrange.Engine.Pipelines.default/0`, `agents/FR-396`); with no
      pipeline registered, the graph is empty;
    * `stages:` and `modules:` -- the stage list and role modules (default
      the pipeline's), also read from `config :lagrange_engine, Lagrange.Engine.Atlas`.
  """
  @spec build(keyword()) :: t()
  def build(opts \\ []) do
    opts = Keyword.merge(Lagrange.Config.get_env(:lagrange_engine, __MODULE__, []), opts)
    plan = Keyword.get(opts, :plan, :pro)
    context = Keyword.get(opts, :context) || %Context{plan: plan, tiers: Defaults.tiers()}

    case pipeline_module(Keyword.get(opts, :pipeline)) do
      nil -> %__MODULE__{plan: plan, queues: queues()}
      pipeline -> build(opts, plan, context, pipeline)
    end
  end

  defp build(opts, plan, context, pipeline) do
    stages =
      Keyword.get_lazy(opts, :stages, fn -> Pipeline.stages(Keyword.get(opts, :pipeline)) end)

    modules = modules(stages, Keyword.get(opts, :modules, %{}))
    map = map_node()
    map_gates = Pipelines.map_gates(pipeline)
    declarations = Artifacts.declarations(pipeline, stages, &gate_node(&1, {map, map_gates}))

    stage_rows = Enum.with_index(stages, &stage_row(&1, &2, modules))

    nodes =
      nodes(
        stages,
        stage_rows,
        modules,
        context,
        Map.new(declarations),
        {pipeline, map, map_gates}
      )

    edges = edges(stages, pipeline, {map, map_gates})
    flow = flow(stage_rows, nodes, edges)

    %__MODULE__{
      plan: plan,
      stages: stage_rows,
      nodes: nodes,
      edges: edges,
      flow: flow,
      artifacts: artifacts(pipeline, declarations, nodes),
      findings: findings(flow, nodes, stage_rows, edges, stages, context),
      queues: queues()
    }
  end

  @doc "The node `id` names, or `nil`."
  @spec node(t(), String.t()) :: map() | nil
  def node(%__MODULE__{nodes: nodes}, id), do: Enum.find(nodes, &(&1.id == id))

  @doc "The graph as plain JSON-ready maps."
  @spec to_json(t()) :: map()
  def to_json(%__MODULE__{} = atlas) do
    atlas
    |> Map.from_struct()
    |> plain()
  end

  defp plain(%{__struct__: _} = struct), do: struct |> Map.from_struct() |> plain()
  defp plain(map) when is_map(map), do: Map.new(map, fn {k, v} -> {to_string(k), plain(v)} end)
  defp plain(list) when is_list(list), do: Enum.map(list, &plain/1)
  defp plain(tuple) when is_tuple(tuple), do: tuple |> Tuple.to_list() |> plain()
  defp plain(atom) when is_atom(atom) and atom not in [nil, true, false], do: to_string(atom)
  defp plain(other), do: other

  defp modules(stages, overrides) do
    for %Stage{role: role} <- stages, into: %{} do
      case Map.fetch(overrides, role) do
        {:ok, module} -> {role, module}
        :error -> {role, role_module(role)}
      end
    end
  end

  defp role_module(role) do
    case Base.module_for(role) do
      {:ok, module} -> module
      _none -> nil
    end
  rescue
    _unknown -> nil
  end

  defp stage_row(%Stage{} = stage, index, modules) do
    module = modules[stage.role]

    %{
      index: index,
      id: stage_id(stage),
      role: stage.role,
      pass: stage.pass,
      gate: gate_of(stage),
      next: next_label(stage.next),
      output: output_keys(module, stage.pass),
      hooks: hooks(stage),
      platform_reads: platform_reads(stage),
      preconditions: stage.preconditions
    }
  end

  @doc false
  @spec stage_id(Stage.t()) :: String.t()
  def stage_id(%Stage{role: role, pass: nil}), do: Atom.to_string(role)
  def stage_id(%Stage{role: role, pass: pass}), do: "#{role}.#{pass}"

  defp next_label({:role, role}), do: Atom.to_string(role)
  defp next_label({:role, role, pass}), do: "#{role}.#{pass}"
  defp next_label(other), do: inspect(other)

  defp hooks(%Stage{} = stage) do
    %{
      preflight: Enum.map(stage.preflight, &mfa/1),
      after: Enum.map(check_hooks(stage), &mfa/1),
      effects: Enum.map(stage.effects, &mfa/1),
      guard: mfa(stage.guard),
      opener: mfa(stage.opener),
      salvage: mfa(stage.salvage)
    }
  end

  defp platform_reads(%Stage{} = stage) do
    asks = if stage.asks, do: {stage.asks, :ask?}
    hooks = [stage.guard, asks | check_hooks(stage) ++ stage.effects ++ stage.preflight]

    for {module, fun} <- Enum.reject(hooks, &is_nil/1),
        Code.ensure_loaded?(module) and function_exported?(module, :output_reads, 1),
        key <- module.output_reads(fun),
        do: {key, mfa({module, fun})}
  end

  @doc false
  @spec check_hooks(Stage.t()) :: [{module(), :judge}]
  def check_hooks(%Stage{after: names}) do
    declared = Map.new(Pipeline.Info.checks(Pipelines.configured()), &{&1.name, &1})

    for name <- names, check = declared[name], do: {check.implementation, :judge}
  end

  defp mfa(nil), do: nil
  defp mfa({module, fun}), do: "#{inspect(module)}.#{fun}"

  defp contract(nil, _pass), do: nil

  defp contract(module, pass) do
    if Code.ensure_loaded?(module) and function_exported?(module, :contracts, 0) do
      contracts = module.contracts()
      Map.get(contracts, pass) || Map.get(contracts, :execute)
    end
  end

  defp output_keys(module, pass) do
    case contract(module, pass) do
      %OutputContract{} = contract -> OutputContract.names(contract)
      nil -> []
    end
  end

  defp plan_keys(module) do
    with true <- module != nil and Code.ensure_loaded?(module),
         true <- function_exported?(module, :contracts, 0),
         %OutputContract{} = plan <- Map.get(module.contracts(), :plan) do
      OutputContract.names(plan)
    else
      _none -> []
    end
  end

  defp reads(nil), do: []

  defp reads(module) do
    if Code.ensure_loaded?(module) and function_exported?(module, :reads, 0),
      do: module.reads(),
      else: []
  end

  defp declared(nil, _fun, default), do: default

  defp declared(module, fun, default) do
    if Code.ensure_loaded?(module) and function_exported?(module, fun, 0),
      do: apply(module, fun, []),
      else: default
  end

  defp pipeline_module(pipeline) do
    case Pipelines.fetch(pipeline) do
      {:ok, module} -> module
      :error -> Pipelines.configured()
    end
  end

  defp gate_node(gate, {map, map_gates}) do
    if gate in map_gates, do: map.id, else: "gate:#{gate}"
  end

  defp map_node,
    do: Map.merge(@map_node, Pipelines.call(Pipelines.observer(), :map_node, [], %{}))

  defp artifacts(pipeline, declarations, nodes) do
    ids = MapSet.new(nodes, & &1.id)
    present = Enum.filter(declarations, fn {id, _declared} -> MapSet.member?(ids, id) end)

    pipeline
    |> Artifacts.shared(present)
    |> Artifacts.resolve(present)
  end

  defp calls(nil), do: []

  defp calls(module) do
    if Code.ensure_loaded?(module) and function_exported?(module, :__calls__, 0),
      do: for({call, variables} <- module.__calls__(), do: %{call: call, variables: variables}),
      else: []
  end

  defp nodes(stages, stage_rows, modules, context, declarations, {pipeline, map, map_gates}) do
    roles = stages |> Enum.map(& &1.role) |> Enum.uniq()

    role_nodes =
      Enum.map(roles, fn role ->
        role_node(
          {pipeline, role},
          Enum.filter(stage_rows, &(&1.role == role)),
          modules[role],
          context,
          Map.get(declarations, Atom.to_string(role), [])
        )
      end)

    case Enum.find_index(stages, &(&1.gate in map_gates)) do
      nil ->
        role_nodes

      _index ->
        step = map_step(map, context, Map.get(declarations, map.id, []))
        {before, rest} = Enum.split_while(role_nodes, &(not mapping?(&1, map_gates)))

        case rest do
          [phase | after_phase] -> before ++ [phase, step | after_phase]
          [] -> role_nodes ++ [step]
        end
    end
  end

  defp mapping?(%{passes: passes}, map_gates),
    do: Enum.any?(passes, &(&1.gate in map_gates))

  defp role_node({pipeline, role}, rows, module, context, artifacts) do
    subject = Atom.to_string(role)
    resolved = Profiles.resolve(subject, context)

    %{
      id: subject,
      kind: :role,
      role: role,
      label: label(role),
      passes: rows,
      calls: calls(module),
      plan_output: plan_keys(module),
      job: declared(module, :job, nil),
      artifacts: artifacts,
      reads: Enum.sort(reads(module)),
      profile: profile(subject, resolved),
      tools: StageTools.granted(pipeline, role),
      queue: worker_queue(Lagrange.Engine.Workers.StageWorker),
      skills: []
    }
  end

  defp map_step(map, context, artifacts) do
    subject = PromptSubject.method_root() || map.id
    resolved = Profiles.resolve(subject, context)

    %{
      id: map.id,
      kind: :map,
      role: nil,
      label: map.label,
      title: map.title,
      passes: [],
      calls: [],
      plan_output: [],
      job: map.job,
      artifacts: artifacts,
      reads: [],
      profile: profile(subject, resolved),
      tools: Grants.ceilings(:variant),
      queue: worker_queue(Pipelines.call(Pipelines.observer(), :method_worker, [], nil)),
      skills: Pipelines.call(Pipelines.observer(), :methods, [], [])
    }
  end

  defp label(role), do: role |> Atom.to_string() |> String.capitalize()

  defp profile(subject, resolved) do
    %{
      subject: subject,
      tier: resolved.tier,
      model: resolved.model,
      effort: resolved.effort,
      ladder: Enum.map(resolved.profile.ladder, &Map.take(&1, [:effort, :tier])),
      max_turns: resolved.max_turns,
      tools: tools(resolved.tools),
      prompt: prompt_version(resolved.profile.prompt),
      prompt_subject: if(subject in PromptSubject.all(), do: subject),
      clamped: clamped(resolved)
    }
  end

  defp clamped(resolved) do
    for {field, %Source{clamped_from: from, cap: cap}} <- resolved.provenance,
        from != nil,
        do: %{field: field, from: from, to: Map.get(resolved, field), plan: cap && cap[:plan]}
  end

  defp tools(:default), do: "default"
  defp tools(tools) when is_list(tools), do: tools
  defp tools(_other), do: []

  defp prompt_version(version) when is_integer(version), do: "v#{version}"
  defp prompt_version(_shipped), do: "shipped"

  defp worker_queue(nil), do: nil

  defp worker_queue(worker) do
    if Code.ensure_loaded?(worker) and function_exported?(worker, :__opts__, 0),
      do: worker.__opts__() |> Keyword.get(:queue) |> to_string()
  end

  defp queues do
    for {name, limit} <- Lagrange.Engine.Config.queues() do
      %{name: to_string(name), limit: limit_of(limit)}
    end
  end

  defp limit_of(limit) when is_integer(limit), do: limit
  defp limit_of(opts) when is_list(opts), do: Keyword.get(opts, :limit)
  defp limit_of(_other), do: nil

  defp edges(stages, pipeline, {map, map_gates}) do
    judges = Pipelines.roles_with(pipeline, :judges)
    repairs_to = Pipeline.repairs_to(pipeline)

    handoffs =
      Enum.flat_map(stages, fn %Stage{} = stage ->
        case target(stage.next) do
          nil ->
            []

          target ->
            gate = gate_of(stage)
            [edge(stage, target, if(gate, do: :gate, else: :handoff), gate)]
        end
      end)

    repairs =
      for %Stage{} = stage <- stages,
          stage.role in judges or stage.after != [],
          Enum.any?(stages, &(&1.role == repairs_to)) do
        %{
          from: stage_id(stage),
          to: Atom.to_string(repairs_to),
          kind: :repair,
          gate: nil
        }
      end

    mapped =
      for %Stage{gate: gate} = stage <- stages,
          gate in map_gates,
          edge <- [
            %{from: stage_id(stage), to: map.id, kind: :map, gate: nil},
            %{from: map.id, to: stage_id(stage), kind: :map, gate: gate}
          ],
          do: edge

    handoffs ++ repairs ++ mapped
  end

  defp gate_of(%Stage{gate: nil, asks: asks}) when not is_nil(asks), do: asks.kind()
  defp gate_of(%Stage{gate: gate}), do: gate

  defp edge(stage, target, kind, gate),
    do: %{from: stage_id(stage), to: target, kind: kind, gate: gate}

  defp target({:role, role}), do: Atom.to_string(role)
  defp target({:role, role, pass}), do: "#{role}.#{pass}"
  defp target(_complete), do: nil

  defp role_of(id), do: id |> String.split(".") |> hd()

  defp predecessors(edges, role) do
    for %{from: from, to: to, kind: kind} <- edges,
        kind in [:handoff, :gate, :repair],
        role_of(to) == role,
        uniq: true,
        do: from
  end

  defp flow(stage_rows, nodes, edges) do
    readers = for node <- nodes, path <- node.reads, do: {node.id, path}

    outputs =
      for row <- stage_rows, key <- row.output do
        consumers = consumers(row, key, readers, edges)
        engine = engine_reader(row, key)

        %{
          key: key,
          subject: "#{row.id}.#{key}",
          producer: row.id,
          carriers: carriers_of(row, key, edges),
          readers: consumers,
          engine: engine,
          unconsumed: consumers == [] and engine == nil
        }
      end

    carried =
      for entry <- Pipeline.carried() do
        %{
          key: entry.key,
          subject: entry.key,
          producer: producer_label(entry),
          carriers: Enum.map(entry.carriers, &Atom.to_string/1),
          readers: for({id, path} <- readers, root(path) == entry.key, uniq: true, do: id),
          engine: nil,
          unconsumed: false
        }
      end

    outputs ++ carried
  end

  defp producer_label(%{producer: :engine, by: by}), do: "engine: #{by}"
  defp producer_label(%{producer: :person, by: by}), do: "person: #{by}"
  defp producer_label(%{producer: :predecessor}), do: "the previous stage"
  defp producer_label(%{producer: role, from: from}), do: "#{role}.#{from}"

  defp root(path), do: path |> String.split(".") |> hd()

  defp engine_reader(row, key) do
    Enum.find_value(row.platform_reads ++ Pipeline.engine_reads(row.role), fn {read, by} ->
      if read == key, do: by
    end)
  end

  defp carriers_of(row, key, edges) do
    handoff = if successors(row.id, edges) != [], do: ["handoff"], else: []

    carried =
      for %{producer: producer, from: from, key: as} <-
            Enum.filter(Pipeline.carried(), &Map.has_key?(&1, :from)),
          producer == row.role and from in [key, "output"],
          do: as

    Enum.uniq(handoff ++ carried)
  end

  defp successors(id, edges),
    do: for(%{from: ^id, to: to, kind: kind} <- edges, kind != :map, do: to)

  defp consumers(row, key, readers, edges) do
    for {reader, path} <- readers,
        reads_output?(row, key, reader, path, edges),
        uniq: true,
        do: reader
  end

  defp reads_output?(row, key, reader, path, edges) do
    by_handoff =
      path == "handoff.output.#{key}" and row.id in predecessors(edges, reader)

    by_carry =
      Enum.any?(Pipeline.carried(), fn entry ->
        Map.get(entry, :producer) == row.role and
          ((Map.get(entry, :from) == key and path == entry.key) or
             (Map.get(entry, :from) == "output" and path == "#{entry.key}.#{key}"))
      end)

    by_handoff or by_carry
  end

  defp findings(flow, nodes, stage_rows, edges, stages, context) do
    unconsumed =
      for %{unconsumed: true} = row <- flow do
        finding(:unconsumed, :warning, role_of(row.producer), row.subject,
          message: "#{row.subject} is read by no later stage and not by the platform.",
          remedy:
            "Read it in a later stage, declare its platform reader, or drop it from the reply.",
          producer: row.producer,
          key: row.key
        )
      end

    unmet =
      for node <- nodes, path <- node.reads, not met?(node.id, path, stage_rows, edges) do
        finding(:unmet, :error, node.id, "#{node.id}:#{path}",
          message: "#{node.id} reads #{path}, which no earlier stage produces.",
          remedy: "Read it from where the run carries it, or add it to an earlier stage's reply.",
          reader: node.id,
          path: path
        )
      end

    unconsumed ++
      unmet ++
      unbound(nodes) ++
      clamps(nodes) ++
      exits(stages) ++
      unreachable(stages, edges) ++
      repair_bound(edges) ++
      unknown_subjects(context) ++ ungranted_tools(nodes)
  end

  defp finding(kind, severity, node, subject, fields) do
    Map.merge(%{kind: kind, severity: severity, node: node, subject: subject}, Map.new(fields))
  end

  defp unbound(nodes) do
    for %{profile: %{tier: tier, model: nil}} = node <- nodes, tier != nil do
      finding(:unbound_tier, :error, node.id, "#{node.id}:#{tier}",
        message: "#{node.id} runs on the #{tier} tier, which is bound to no model.",
        remedy: "Bind #{tier} on Model tiers, or give the profile a bound tier."
      )
    end
  end

  defp clamps(nodes) do
    for node <- nodes, clamp <- Map.get(node.profile, :clamped, []) do
      finding(:clamped, :info, node.id, "#{node.id}:#{clamp.field}",
        message:
          "#{node.id}'s #{clamp.field} #{clamp.from} is lowered to #{clamp.to} by the #{clamp.plan} plan cap.",
        remedy: "Raise the cap on Plan caps if this role needs #{clamp.from}."
      )
    end
  end

  defp exits(stages) do
    ids = MapSet.new(stages, &stage_id/1)
    roles = MapSet.new(stages, &Atom.to_string(&1.role))

    for %Stage{next: next} = stage <- stages,
        next != :complete,
        target = target(next),
        target == nil or not (MapSet.member?(ids, target) or MapSet.member?(roles, target)) do
      finding(:no_exit, :error, Atom.to_string(stage.role), stage_id(stage),
        message: "#{stage_id(stage)} hands on to #{next_label(next)}, which is no stage.",
        remedy: "Point its next: at a stage of the pipeline, or at :complete."
      )
    end
  end

  defp unreachable([], _edges), do: []

  defp unreachable([first | _] = stages, edges) do
    reached = reach(MapSet.new([stage_id(first)]), [stage_id(first)], edges)

    for %Stage{} = stage <- stages,
        not reached?(stage, stages, reached) do
      finding(:unreachable, :warning, Atom.to_string(stage.role), stage_id(stage),
        message: "#{stage_id(stage)} is reached by no edge from #{stage_id(first)}.",
        remedy: "Hand on to it from an earlier stage, or remove it from the pipeline."
      )
    end
  end

  defp reach(reached, [], _edges), do: reached

  defp reach(reached, [id | rest], edges) do
    next =
      for %{from: from, to: to, kind: kind} <- edges,
          kind in [:handoff, :gate, :repair],
          from == id or role_of(from) == id,
          not MapSet.member?(reached, to),
          uniq: true,
          do: to

    reach(Enum.into(next, reached), rest ++ next, edges)
  end

  defp reached?(stage, stages, reached) do
    id = stage_id(stage)
    role = Atom.to_string(stage.role)
    first_of_role? = Enum.find(stages, &(&1.role == stage.role)) == stage

    MapSet.member?(reached, id) or (first_of_role? and MapSet.member?(reached, role))
  end

  defp repair_bound(edges) do
    with %{to: repairs_to} <- Enum.find(edges, &(&1.kind == :repair)),
         {:error, _unconfigured} <- Pipeline.verification_bound() do
      [
        finding(:unbounded_repair, :error, repairs_to, "repair:#{repairs_to}",
          message: "The repair loop back to #{repairs_to} has no configured bound.",
          remedy: "Set config :lagrange_engine, Lagrange.Engine.Pipeline, verification_bound:."
        )
      ]
    else
      _bounded -> []
    end
  end

  defp unknown_subjects(%Context{layers: layers}) do
    for layer <- layers || [], not Subjects.valid?(layer.subject), uniq: true do
      finding(:unknown_subject, :warning, nil, "#{layer.scope}:#{layer.subject}",
        message:
          "A #{layer.scope} layer#{key(layer.scope_key)} names #{inspect(layer.subject)}, which is no subject.",
        remedy: "Retire the layer, or publish its settings under an existing subject."
      )
    end
  end

  defp unknown_subjects(_context), do: []

  defp key(nil), do: ""
  defp key(scope_key), do: " (#{scope_key})"

  defp ungranted_tools(nodes) do
    known = Map.keys(Map.merge(Grants.ceilings(:variant), Grants.ceilings(:run)))

    for %{kind: :role} = node <- nodes,
        text = prompt_text(node.id),
        tool <- known,
        not Map.has_key?(node.tools, tool),
        String.contains?(text, "`#{tool}`") do
      finding(:ungranted_tool, :warning, node.id, "#{node.id}:#{tool}",
        message: "#{node.id}'s prompt names the #{tool} tool, which the role is not granted.",
        remedy: "Grant #{tool} to the role, or drop it from the prompt."
      )
    end
  end

  defp prompt_text(subject) do
    case PromptSubject.shipped(subject) do
      %{identity: identity, methods: methods} ->
        Enum.join([identity || "" | Map.values(methods)], "\n")

      nil ->
        ""
    end
  rescue
    _unreadable -> ""
  end

  @doc false
  @spec producers(t(), String.t(), String.t()) :: [String.t()]
  def producers(%__MODULE__{stages: stage_rows, edges: edges}, reader, path),
    do: sources(reader, path, stage_rows, edges)

  defp met?(reader, path, stage_rows, edges), do: sources(reader, path, stage_rows, edges) != []

  defp sources(reader, path, stage_rows, edges) do
    case String.split(path, ".") do
      ["handoff", "output", key | _] ->
        preds = predecessors(edges, reader)
        for row <- stage_rows, row.id in preds, key in row.output, do: "#{row.id}.#{key}"

      ["handoff" | _] ->
        ["engine: the handoff"]

      [root | rest] ->
        case Enum.find(Pipeline.carried(), &(&1.key == root)) do
          nil -> []
          %{from: "output", producer: role} -> carried_output(stage_rows, role, rest)
          entry -> [producer_label(entry)]
        end
    end
  end

  defp carried_output(stage_rows, role, [key | _]) do
    for row <- stage_rows, row.role == role, key in row.output, uniq: true, do: "#{row.id}.#{key}"
  end

  defp carried_output(_stage_rows, role, []), do: ["#{role}.output"]
end
