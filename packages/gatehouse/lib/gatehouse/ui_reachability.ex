defmodule Gatehouse.UiReachability do
  @moduledoc """
  The UI reachability check of an Ash and Phoenix product
  (`verification/FR-9162`, `verification/FR-9163`, `verification/FR-9164`,
  `verification/FR-9165`). `check/1` takes every input as an argument and
  returns `%{findings:, notes:}`.

  The screen entry points are the GET routes of the routers outside the
  excluded prefixes and outside modules compiled from `test/`: a LiveView's
  callbacks and its `live_session` `on_mount/4` hooks, every public function
  of a controller. A module literal in a reached function adds a live
  component's callbacks, a Reactor saga's steps and a UI declaration's
  actions (`Gatehouse.UiReachability.Declarations`). A LiveView whose
  `mount/3` names a UI declaration is a derived screen, and its route is
  reached. Other LiveView routes are reached from `/`, the navigation paths
  and the `public` rows, through the screen modules and their `~p` links.

  An exemption row is `<target> | <kind> | <proof> | <reason>`, the target
  `Module#action`, `route <path>` or `task <name>`.
  """
  @moduledoc tier: :internal
  @compile {:no_warn_undefined,
            [
              Ash.Domain.Info,
              Ash.Resource.Info,
              AshOban.Info,
              AshJsonApi.Resource.Info,
              Reactor.Info,
              Spark.Dsl
            ]}

  alias Gatehouse.UiReachability.{Calls, Declarations}

  @live_callbacks [mount: 3, render: 1, handle_params: 3, handle_event: 3, handle_info: 2] ++
                    [handle_async: 3]
  @component_callbacks [update: 2, render: 1, handle_event: 3]
  @kinds %{
    action: ~w(background called_by system dispatch loaded library api_only operator debt),
    route: ~w(public debt),
    task: ~w(operator)
  }
  @min_reason_length 10
  @release_boot_functions [:start, :start_app, :load_app]

  @doc """
  The findings and notes over `input`: `beams` (`[{module, bytecode}]`),
  `domains`, `routers`, `navigation` (paths), `release` (the module whose
  functions are tasks beside the `Mix.Tasks.*` of `lib/`), `rows` (a text or
  `[{file, text}]`), `base_rows` (the base's rows as one text, `nil` when the
  base has none), `change_ids` and `excluded` (path prefixes).
  """
  def check(%{beams: beams} = input) do
    read = Calls.read(beams)
    tested = for {module, "test/" <> _} <- read.files, into: MapSet.new(), do: module
    domains = Enum.reject(input.domains, &(&1 in tested))
    routes = screen_routes(input.routers, Map.get(input, :excluded, []), tested)
    analysis = analyze(read.definitions, domains)
    parsed = parse_rows(input.rows)

    context =
      Map.merge(analysis, %{
        domains: domains,
        routes: routes,
        files: read.files,
        called: reach_from(entries(routes, read.definitions), [], analysis).actions,
        actions: Map.new(checked_actions(domains), &{action_target(&1), &1}),
        live: for(%{live?: true} = route <- routes, into: MapSet.new(), do: route.path),
        reachable: reachable_routes(analysis, routes, input.navigation, parsed.rows),
        tasks: Map.new(tasks(read, input[:release]), &task_entry(&1, read.definitions)),
        change_ids: input.change_ids,
        base_debt: base_debt(Map.get(input, :base_rows))
      })

    findings =
      read.findings ++
        parsed.findings ++
        Enum.flat_map(parsed.rows, &row_findings(&1, context)) ++
        action_findings(context, parsed) ++
        route_findings(context, parsed) ++
        task_findings(context, parsed) ++ navigation_findings(input.navigation, routes)

    %{findings: findings, notes: new_row_notes(parsed.rows, Map.get(input, :base_rows))}
  end

  defp new_row_notes(_rows, nil), do: []

  defp new_row_notes(rows, base) do
    known = MapSet.new(parse_rows(base).rows, &{&1.target, &1.kind})

    for row <- rows, row.kind != "debt", {row.target, row.kind} not in known do
      %{
        file: row.file,
        line: row.line,
        message:
          "#{row.target} | #{row.kind} #{row.via} - new row: #{row.reason}. To fix: on review, check that no screen is needed here"
      }
    end
  end

  defp base_debt(nil), do: nil

  defp base_debt(text),
    do:
      for(
        %{kind: "debt", target: target} <- parse_rows(text).rows,
        into: MapSet.new(),
        do: target
      )

  # Each `Mix.Tasks.*` module compiled from `lib/`, and each public function of `release` but its boot functions.
  defp tasks(read, release) do
    mix_tasks =
      for {module, "lib/" <> _} <- read.files,
          String.starts_with?(Atom.to_string(module), "Elixir.Mix.Tasks."),
          do: module

    release_functions =
      for {{name, _arity}, :def, _meta, _clauses} <- Map.get(read.definitions, release, []),
          name not in @release_boot_functions,
          uniq: true,
          do: {release, name}

    Enum.sort(mix_tasks) ++ release_functions
  end

  defp reachable_routes(analysis, routes, navigation, rows) do
    public = for %{kind: "public", target: "route " <> path} <- rows, do: path
    derived = for route <- routes, derived?(route, analysis), do: route.path

    context = %{
      routes: routes,
      links:
        Map.new(analysis.definitions, fn {module, _} -> {module, links(analysis, module)} end),
      references: references(analysis.graph, analysis.definitions, routes)
    }

    ["/" | navigation ++ public ++ derived]
    |> follow_paths(context, %{routes: MapSet.new(), modules: MapSet.new()})
    |> Map.fetch!(:routes)
  end

  defp derived?(%{live?: true, module: module}, analysis) do
    analysis.graph.modules
    |> Map.get({module, :mount, 3}, MapSet.new())
    |> Enum.any?(&Declarations.declaration?/1)
  end

  defp derived?(_route, _analysis), do: false

  defp follow_paths(paths, context, state),
    do: Enum.reduce(paths, state, &follow_path(&1, context, &2))

  defp follow_path(path, context, state) do
    case route_for(path, context.routes) do
      nil ->
        state

      %{path: template} = route ->
        if template in state.routes do
          state
        else
          state = %{state | routes: MapSet.put(state.routes, template)}
          Enum.reduce([route.module | route.hooks], state, &follow_module(&1, context, &2))
        end
    end
  end

  defp follow_module(module, context, state) do
    if module in state.modules do
      state
    else
      state = %{state | modules: MapSet.put(state.modules, module)}
      state = follow_paths(Map.get(context.links, module, []), context, state)

      context.references
      |> Map.get(module, [])
      |> Enum.reduce(state, &follow_module(&1, context, &2))
    end
  end

  # The first GET route whose template matches `path`, as the router would dispatch it.
  defp route_for(path, routes) do
    segments = segments(path)
    Enum.find(routes, &(&1.verb == :get and matches?(segments(&1.path), segments)))
  end

  defp segments(path), do: path |> without_query() |> String.split("/", trim: true)

  defp matches?([], []), do: true
  defp matches?(["*" <> _ | _], _rest), do: true
  defp matches?([":" <> _ | template], [_ | path]), do: matches?(template, path)
  defp matches?([same | template], [same | path]), do: matches?(template, path)
  defp matches?(_template, _path), do: false

  # `~p` links: Phoenix keeps them as literals in `__phoenix_verify_routes__/1`.
  defp links(analysis, module) do
    clauses =
      for {{:__phoenix_verify_routes__, 1}, _kind, _meta, clauses} <-
            Map.fetch!(analysis.definitions, module),
          {_meta, _args, _guards, body} <- clauses,
          do: body

    {_, paths} =
      Macro.prewalk(clauses, [], fn
        {:%{}, _, [{:__struct__, Phoenix.VerifiedRoutes} | fields]} = node, paths ->
          {node, [fields |> Keyword.fetch!(:test_path) |> without_query() | paths]}

        node, paths ->
          {node, paths}
      end)

    paths
  end

  defp without_query(path), do: path |> String.split("?") |> hd()

  # Only the modules of the screens' namespaces: a screen calls the domain, which calls the mailer,
  # and a link in a mail is not a person's path. `__verify_spark_dsl__/1` names every module of its file.
  defp references(graph, definitions, routes) do
    namespaces =
      routes |> Enum.map(&"Elixir.#{&1.router |> Module.split() |> hd()}.") |> Enum.uniq()

    routers = routes |> Enum.map(& &1.router) |> Enum.uniq()

    for {{module, name, _arity} = node, edges} <- graph.edges,
        name != :__verify_spark_dsl__,
        reduce: %{} do
      acc ->
        called = for {target, _name, _arity} <- edges, do: target
        literals = graph.modules |> Map.get(node, MapSet.new()) |> MapSet.to_list()

        targets =
          for target <- called ++ literals,
              target != module,
              is_map_key(definitions, target),
              String.starts_with?(Atom.to_string(target), namespaces),
              target not in routers,
              target |> Module.split() |> List.last() != "Endpoint",
              do: target

        Map.update(acc, module, targets, &(targets ++ &1))
    end
  end

  @doc """
  The rows of `text` or `[{file, text}]`: `%{rows:, findings:, malformed:}`.
  A blank line or one starting with `#` is skipped; the reason goes last, so
  it may hold `|`.
  """
  def parse_rows(text) when is_binary(text), do: parse_rows([{nil, text}])

  def parse_rows(files) when is_list(files) do
    files
    |> Enum.reduce(%{rows: [], findings: [], malformed: MapSet.new()}, &parse_file/2)
    |> Map.update!(:rows, &Enum.reverse/1)
    |> Map.update!(:findings, &Enum.reverse/1)
  end

  defp parse_file({file, text}, parsed) do
    text
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.reduce(parsed, fn {line, number}, parsed ->
      case String.trim(line) do
        "" -> parsed
        "#" <> _comment -> parsed
        row -> parse_row(row, number, file, parsed)
      end
    end)
  end

  defp parse_row(row, number, file, parsed) do
    columns = row |> String.split("|", parts: 4) |> Enum.map(&String.trim/1)
    target = hd(columns)
    repeated? = Enum.any?(parsed.rows, &(&1.target == target)) or target in parsed.malformed

    case if(repeated?,
           do: "the target is already listed. Keep one row",
           else: row_problem(columns)
         ) do
      nil ->
        [target, kind, via, reason] = columns

        row = %{
          target: target,
          type: target_type(target),
          kind: kind,
          via: via,
          reason: reason,
          file: file,
          line: number
        }

        %{parsed | rows: [row | parsed.rows]}

      problem ->
        finding = %{
          code: :row_malformed,
          target: target,
          file: file,
          line: number,
          message: "#{problem}. Row: #{row}"
        }

        %{
          parsed
          | findings: [finding | parsed.findings],
            malformed: MapSet.put(parsed.malformed, target)
        }
    end
  end

  defp row_problem([target, kind, via, reason]) do
    type = target_type(target)

    cond do
      String.contains?(target, "*") ->
        "a target takes no wildcard. Write each target as its own row"

      type == nil ->
        "the target is not Module#action, route <path> or task <name>. Write it in one of these forms"

      kind not in Enum.flat_map(@kinds, &elem(&1, 1)) ->
        "unknown kind #{kind}. The kinds of this target: #{Enum.join(@kinds[type], ", ")}"

      kind not in @kinds[type] ->
        "kind #{kind} is not for this target. The kinds of this target: #{Enum.join(@kinds[type], ", ")}"

      via == "" ->
        "the proof column is empty: write - when there is no proof"

      String.length(reason) < @min_reason_length ->
        "the reason is under #{@min_reason_length} characters. Write why no screen calls it"

      true ->
        nil
    end
  end

  defp row_problem(_columns), do: "a row has four columns: target | kind | proof | reason"

  defp target_type(target) do
    module = ~S"[A-Z][A-Za-z0-9_]*(?:\.[A-Z][A-Za-z0-9_]*)*"
    function = ~S"[a-z_][A-Za-z0-9_]*[?!]?"

    cond do
      target =~ ~r/^route \/\S*$/ -> :route
      target =~ ~r/^task #{module}(?:\.#{function})?$/ -> :task
      target =~ ~r/^#{module}##{function}$/ -> :action
      true -> nil
    end
  end

  @doc "The `{resource, action}` pairs of `domains`, but those of an `AshPaperTrail` version resource."
  def checked_actions(domains) do
    for domain <- domains,
        resource <- Ash.Domain.Info.resources(domain),
        not paper_trail_version?(resource),
        action <- Ash.Resource.Info.actions(resource),
        do: {resource, action.name}
  end

  defp paper_trail_version?(resource) do
    case resource |> Module.split() |> Enum.split(-1) do
      {[_ | _] = parent, ["Version"]} ->
        parent = Module.concat(parent)

        resource?(parent) and AshPaperTrail.Resource in Ash.Resource.Info.extensions(parent)

      _other ->
        false
    end
  end

  # One map per screen route: `router`, `verb`, `path`, `module`, `live?`, `hooks`.
  defp screen_routes(routers, excluded, tested) do
    for router <- routers,
        route <- router.__routes__(),
        route.verb != :*,
        not Enum.any?(
          excluded,
          &(route.path == &1 or String.starts_with?(route.path, &1 <> "/"))
        ),
        screen = screen(router, route),
        screen.module not in tested,
        do: screen
  end

  defp screen(router, %{metadata: %{phoenix_live_view: {module, _, _, session}}} = route) do
    hooks =
      for %{function: function} <- Map.get(session.extra, :on_mount, []) do
        {:module, hook} = Function.info(function, :module)
        hook
      end

    %{
      router: router,
      verb: route.verb,
      path: route.path,
      module: module,
      live?: true,
      hooks: hooks
    }
  end

  defp screen(router, route),
    do: %{
      router: router,
      verb: route.verb,
      path: route.path,
      module: route.plug,
      live?: false,
      hooks: []
    }

  defp entries(routes, definitions) do
    for route <- routes, node <- route_entries(route, definitions), uniq: true, do: node
  end

  defp route_entries(%{live?: true} = route, _definitions) do
    for(hook <- route.hooks, do: {hook, :on_mount, 4}) ++
      for {name, arity} <- @live_callbacks, do: {route.module, name, arity}
  end

  defp route_entries(route, definitions), do: public_functions(definitions, route.module)

  defp analyze(definitions, domains) do
    %{
      definitions: definitions,
      graph: Calls.graph(definitions),
      found: Calls.actions(definitions, domains)
    }
  end

  defp reach_from(entries, literals, %{definitions: definitions, graph: graph, found: found}) do
    empty = %{functions: MapSet.new(), modules: MapSet.new(), literal_calls: MapSet.new()}
    {expanded, state} = expand(literals, definitions, empty)
    walked = walk(expanded ++ entries, graph, definitions, state)

    screen_calls =
      for {node, calls} <- found.calls, node in walked.functions, call <- calls, do: call

    %{functions: walked.functions, actions: Enum.into(screen_calls, walked.literal_calls)}
  end

  defp walk([], _graph, _definitions, state), do: state

  defp walk([node | rest], graph, definitions, state) do
    if node in state.functions do
      walk(rest, graph, definitions, state)
    else
      state = %{state | functions: MapSet.put(state.functions, node)}
      literals = graph.modules |> Map.get(node, MapSet.new()) |> MapSet.to_list()
      {entries, state} = expand(literals, definitions, state)
      next = graph.edges |> Map.get(node, MapSet.new()) |> MapSet.to_list()
      walk(entries ++ next ++ rest, graph, definitions, state)
    end
  end

  defp expand(modules, definitions, state) do
    Enum.reduce(modules, {[], state}, fn module, {entries, state} ->
      if module in state.modules do
        {entries, state}
      else
        state = %{state | modules: MapSet.put(state.modules, module)}
        literal = literal_entries(module, definitions)
        state = %{state | literal_calls: Enum.into(literal.calls, state.literal_calls)}
        {nested, state} = expand(literal.modules, definitions, state)
        {literal.entries ++ nested ++ entries, state}
      end
    end)
  end

  defp literal_entries(module, definitions) do
    none = %{entries: [], calls: [], modules: []}

    cond do
      Declarations.declaration?(module) -> %{none | calls: Declarations.calls(module)}
      not is_map_key(definitions, module) -> none
      not Code.ensure_loaded?(module) -> none
      live_component?(module) -> %{none | entries: callbacks(module)}
      saga?(module) -> saga_entries(module, definitions)
      true -> none
    end
  end

  defp live_component?(module),
    do: function_exported?(module, :__live__, 0) and module.__live__()[:kind] == :component

  defp callbacks(module),
    do: for({name, arity} <- @component_callbacks, do: {module, name, arity})

  defp saga?(module),
    do:
      Code.ensure_loaded?(Reactor.Info) and Code.ensure_loaded?(module) and
        Spark.Dsl.is?(module, Reactor)

  defp saga_entries(module, definitions) do
    steps = module |> Reactor.Info.reactor() |> Enum.flat_map(&with_nested/1)

    %{
      entries: Enum.flat_map(steps, &step_entries(&1, definitions)),
      calls: Enum.flat_map(steps, &step_calls/1),
      modules: for(%{reactor: reactor} <- steps, is_atom(reactor), do: reactor)
    }
  end

  defp with_nested(entity) when is_struct(entity),
    do: [
      entity
      | entity |> field_values() |> Enum.filter(&is_struct/1) |> Enum.flat_map(&with_nested/1)
    ]

  defp with_nested(_other), do: []

  defp field_values(entity),
    do: entity |> Map.from_struct() |> Map.values() |> Enum.flat_map(&List.wrap/1)

  defp step_entries(entity, definitions) do
    captures =
      for function <- field_values(entity), is_function(function) do
        info = Function.info(function)
        {info[:module], info[:name], info[:arity]}
      end

    captures ++
      case Map.get(entity, :impl) do
        {module, _options} when is_atom(module) -> public_functions(definitions, module)
        module when is_atom(module) -> public_functions(definitions, module)
        _other -> []
      end
  end

  defp step_calls(%{action_step?: true, resource: resource, action: nil, type: type}) do
    case Ash.Resource.Info.primary_action(resource, if(type == :read_one, do: :read, else: type)) do
      %{name: action} -> [{resource, action}]
      nil -> []
    end
  end

  defp step_calls(%{action_step?: true, resource: resource, action: action}),
    do: [{resource, action}]

  defp step_calls(_entity), do: []

  defp public_functions(definitions, module) do
    for {{name, arity}, :def, _meta, _clauses} <- Map.get(definitions, module, []),
        do: {module, name, arity}
  end

  defp action_findings(context, parsed) do
    declared = MapSet.new(parsed.rows, & &1.target)

    for {target, {resource, _} = call} <- context.actions,
        target not in parsed.malformed,
        target not in declared,
        call not in context.called do
      %{
        code: :action_unreachable,
        target: target,
        file: context.files[resource],
        line: nil,
        message:
          "#{target} - no screen calls this action. To fix: call it from a screen (its code interface), declare it in the resource's UI, or list it in the exemptions with a kind and a reason"
      }
    end
  end

  defp route_findings(context, parsed) do
    declared = MapSet.new(parsed.rows, & &1.target)

    for route <- context.routes,
        route.live?,
        target = "route #{route.path}",
        target not in parsed.malformed,
        target not in declared,
        route.path not in context.reachable,
        uniq: true do
      %{
        code: :route_unreachable,
        target: target,
        file: context.files[route.router],
        line: nil,
        message:
          "#{target} - no path leads here from the navigation or a reachable screen. To fix: add it to the navigation, link it with ~p from a reachable screen, or list it public"
      }
    end
  end

  defp task_findings(context, parsed) do
    declared = MapSet.new(parsed.rows, & &1.target)

    for {name, _entries} <- context.tasks,
        target = "task #{name}",
        target not in parsed.malformed,
        target not in declared do
      %{
        code: :task_undeclared,
        target: target,
        file: nil,
        line: nil,
        message:
          "#{target} - a task without a row. To fix: give what it does a screen, or list it as an operator task"
      }
    end
  end

  defp navigation_findings(navigation, routes) do
    for path <- Enum.uniq(navigation), route_for(path, routes) == nil do
      %{
        code: :navigation_path_unknown,
        target: path,
        file: nil,
        line: nil,
        message:
          "#{path} - a navigation path no route serves. To fix: correct the path or add its route"
      }
    end
  end

  defp action_target({resource, action}), do: "#{inspect(resource)}##{action}"

  defp task_entry({module, function}, definitions),
    do:
      {"#{inspect(module)}.#{function}",
       for({^module, ^function, _} = node <- public_functions(definitions, module), do: node)}

  defp task_entry(module, definitions),
    do: {inspect(module), public_functions(definitions, module)}

  defp row_findings(row, context) do
    cond do
      not known_target?(row, context) ->
        [row_finding(:row_unknown_target, row, unknown(row.type))]

      stale?(row, context) ->
        [row_finding(:row_stale, row, "a screen already reaches it. Remove the row")]

      row.kind == "debt" ->
        debt_findings(row, context)

      proven?(row, context) ->
        []

      true ->
        [
          row_finding(
            :row_via_unproven,
            row,
            "#{row.kind} #{row.via} - #{unproven(row, context)}. Check the row or its kind"
          )
        ]
    end
  end

  defp unknown(:action), do: "no such action. Remove the row"
  defp unknown(:route), do: "no such LiveView route. Remove the row"
  defp unknown(:task), do: "no such task. Remove the row"

  defp known_target?(%{type: :action, target: target}, context),
    do: is_map_key(context.actions, target)

  defp known_target?(%{type: :route, target: "route " <> path}, context), do: path in context.live

  defp known_target?(%{type: :task, target: "task " <> name}, context),
    do: is_map_key(context.tasks, name)

  defp stale?(%{type: :action, target: target}, context),
    do: context.actions[target] in context.called

  defp stale?(%{type: :route, kind: "debt", target: "route " <> path}, context),
    do: path in context.reachable

  defp stale?(_row, _context), do: false

  defp debt_findings(row, context) do
    unknown =
      if row.via in context.change_ids,
        do: [],
        else: [
          row_finding(
            :row_unknown_change,
            row,
            "change #{row.via} is not open. Name the change that closes the debt"
          )
        ]

    added =
      if context.base_debt != nil and row.target not in context.base_debt,
        do: [
          row_finding(
            :debt_added,
            row,
            "new debt. Give it a screen, or list it under the kind it is"
          )
        ],
        else: []

    unknown ++ added
  end

  defp proven?(%{kind: "background", via: "AshOban"} = row, context) do
    {resource, action} = context.actions[row.target]

    Code.ensure_loaded?(AshOban.Info) and
      resource
      |> AshOban.Info.oban_triggers()
      |> Enum.any?(&(action in [&1.action, &1.read_action, &1.worker_read_action]))
  end

  defp proven?(%{kind: kind} = row, context) when kind in ~w(background system),
    do: module_reaches?(row, context)

  defp proven?(%{kind: "called_by", via: via} = row, context) do
    case String.split(via, "#") do
      [resource, host] -> names_action?(Module.concat([resource]), host, row, context)
      [_module] -> module_reaches?(row, context)
      _other -> false
    end
  end

  defp proven?(%{kind: "dispatch", via: via} = row, context) do
    module = Module.concat([via])
    {_resource, action} = context.actions[row.target]

    Enum.any?(context.found.ambiguous, fn {{caller, _name, _arity}, name} ->
      caller == module and name in [action, nil]
    end)
  end

  defp proven?(%{kind: "loaded", via: via} = row, context) do
    {resource, action} = context.actions[row.target]
    source = Module.concat([via])

    match?(%{name: ^action}, Ash.Resource.Info.primary_action(resource, :read)) and
      resource?(source) and
      Enum.any?(Ash.Resource.Info.relationships(source), &(&1.destination == resource))
  end

  defp proven?(%{kind: "library", via: via} = row, context) do
    {resource, _action} = context.actions[row.target]
    Module.concat([via]) in Ash.Resource.Info.extensions(resource)
  end

  defp proven?(%{kind: "api_only", via: "-"} = row, context) do
    {resource, action} = context.actions[row.target]

    Code.ensure_loaded?(AshJsonApi.Resource.Info) and
      resource
      |> AshJsonApi.Resource.Info.routes(context.domains)
      |> Enum.any?(&(&1.action == action))
  end

  defp proven?(%{kind: "operator", type: :action, via: via} = row, context) do
    case Map.fetch(context.tasks, via) do
      {:ok, entries} -> context.actions[row.target] in reach_from(entries, [], context).actions
      :error -> false
    end
  end

  defp proven?(%{kind: kind, type: type, via: "-"}, _context)
       when (kind == "operator" and type == :task) or kind == "public",
       do: true

  defp proven?(_row, _context), do: false

  defp module_reaches?(%{via: via, target: target}, context) do
    module = Module.concat([via])
    entries = if saga?(module), do: [], else: public_functions(context.definitions, module)
    context.actions[target] in reach_from(entries, [module], context).actions
  end

  # `change {WriteMembership, action: :block}` names its action; an option key does not.
  defp names_action?(resource, host, row, context) do
    {_resource, action} = context.actions[row.target]

    with true <- resource?(resource),
         %{changes: changes} <-
           Enum.find(Ash.Resource.Info.actions(resource), &(Atom.to_string(&1.name) == host)) do
      Enum.any?(changes, &mentions?(Map.get(&1, :change), action))
    else
      _not_proven -> false
    end
  end

  defp mentions?(term, atom) when is_list(term) do
    values = if Keyword.keyword?(term), do: Keyword.values(term), else: term
    Enum.any?(values, &mentions?(&1, atom))
  end

  defp mentions?(term, atom) when is_tuple(term), do: term |> Tuple.to_list() |> mentions?(atom)

  defp mentions?(term, atom) when is_map(term) and not is_struct(term),
    do: term |> Map.values() |> mentions?(atom)

  defp mentions?(term, atom), do: term == atom

  defp resource?(module), do: Code.ensure_loaded?(module) and Ash.Resource.Info.resource?(module)

  defp unproven(%{kind: "background", via: "AshOban"}, _context),
    do: "the action is not in the AshOban triggers of its resource"

  defp unproven(%{kind: "called_by", via: via}, _context) do
    if String.contains?(via, "#"),
      do: "the changes of #{via} do not name this action",
      else: "no call from #{via} reaches the action"
  end

  defp unproven(%{kind: kind, via: via}, _context) when kind in ~w(background system),
    do: "no call from #{via} reaches the action"

  defp unproven(%{kind: "dispatch", via: via}, _context),
    do: "#{via} has no unresolved call by this name or by a name in a variable"

  defp unproven(%{kind: "loaded", via: via}, _context),
    do: "it needs the primary read of the target and a relationship to it in #{via}"

  defp unproven(%{kind: "library", via: via}, _context),
    do: "the extension #{via} is not on the target resource"

  defp unproven(%{kind: "api_only"}, _context), do: "the action has no JSON API route"

  defp unproven(%{kind: "operator", type: :action, via: via}, context) do
    if is_map_key(context.tasks, via),
      do: "no call from #{via} reaches the action",
      else: "#{via} is not a task"
  end

  defp unproven(_row, _context), do: "this kind takes - in the proof column"

  defp row_finding(code, row, text),
    do: %{
      code: code,
      target: row.target,
      file: row.file,
      line: row.line,
      message: "#{row.target} - #{text}"
    }
end
