defmodule Lagrange.Loop.Tasks do
  @moduledoc """
  The task picker (`coding-loop/FR-002`): a change's open tasks in
  `tasks.md` order, skipping a task that waits on someone
  (`{operator: ...}`), each with its write set (`coding-loop/FR-051`) and
  its estimate (`{tokens: N}`, `coding-loop/FR-052`). A task deferred by
  `{later: R}` gets no run and no `skipped` event, so it holds nothing
  (`coding-loop/FR-2635`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Ready
  alias Gatehouse.OpenSpec.Tasks, as: Parser

  @scenario ~r/`?([a-z0-9-]+\/FR-\d+(?:\/S\d+)?)`?/

  @doc "The path of `change`'s `tasks.md` under `root`."
  @spec file(Path.t(), String.t()) :: Path.t()
  def file(root, change), do: Path.join([root, "openspec", "changes", change, "tasks.md"])

  @doc "Every task of `change` under `root`, each with its write set and estimate."
  @spec all(Path.t(), String.t()) :: [map()]
  def all(root, change) do
    contract = contract(root, change)

    root
    |> file(change)
    |> read()
    |> Parser.parse()
    |> Enum.map(&enrich(&1, change, contract))
  end

  @doc "The tasks of `change` the loop starts a run for: open, numbered, not deferred and waiting on no one."
  @spec open(Path.t(), String.t()) :: [map()]
  def open(root, change), do: Enum.filter(all(root, change), &runnable?/1)

  @doc """
  Splits `change`'s open tasks into those the loop runs and those it skips with
  the reason (`coding-loop/FR-235`): an attended task, one that opens with
  a person tag (`coding-loop/FR-12462`) or carries one of the product's
  `openspec: [person_markers:]` (`coding-loop/FR-891`), one
  that waits for another change to land while that change is still under
  `openspec/changes/`, one an unmet `depends_on` change outside `:line`
  (the loop's changes, default `change` alone) holds
  (`verification/FR-9123`, `coding-loop/FR-2104`), or one whose Verify
  names a Mix task the checkout does not define (`verification/FR-1178`). A task with open subtasks
  closes with its last one and gets no run of its own (`coding-loop/FR-469`).
  A task marked `{hold: R}` in the tree or in the `tasks.md` of the ref
  `:base` is skipped with every open task after it, one marked `{skip: R}`
  alone (`coding-loop/FR-430`). `:defined` is the checkout's Mix tasks as
  `Gatehouse.OpenSpec.Ready.defined/1` read them; without it the checkout is
  read (`coding-loop/FR-417`). `:roadmap` is `root`'s roadmap, built when
  absent. `:settings` is `root`'s `Gatehouse.OpenSpec.settings/1`, read when absent.
  """
  @spec pick(Path.t(), String.t(), keyword()) :: {[map()], [{map(), String.t()}]}
  def pick(root, change, opts \\ []) do
    all = all(root, change)
    settings = opts[:settings] || Gatehouse.OpenSpec.settings(root)
    markers = settings[:person_markers]
    ready = [settings: settings] ++ Keyword.take(opts, [:defined])

    unready =
      for %{level: :error, kind: kind} = f <-
            Ready.tasks(root, change, all, ready),
          kind in [:mix_task, :waits, :scr],
          reduce: %{},
          do: (acc -> Map.put_new(acc, f.task, f.message))

    line = opts[:line] || [change]

    held =
      for {task, deps} <- Ready.held(root, change, opts[:roadmap]),
          deps = Enum.reject(deps, &(elem(&1, 0) in line)),
          deps != [],
          into: %{},
          do: {task, held_reason(deps)}

    unready = Map.merge(held, unready)
    tasks = Enum.filter(all, &runnable?/1)
    unready = Map.merge(group_holds(tasks, unready), unready)

    tasks =
      Enum.reject(tasks, fn t -> Enum.any?(tasks, &String.starts_with?(&1.id, t.id <> ".")) end)

    base = marks(base_tasks(root, change, opts[:base]), " on the base")
    marked = marked(tasks, Map.merge(marks(all, ""), base))

    skipped =
      for t <- tasks,
          reason = marked[t.id] || attended(t, markers) || unready[t.id],
          do: {t, reason}

    skipped = skipped ++ unrun_waits(all, tasks -- Enum.map(skipped, &elem(&1, 0)))
    {tasks -- Enum.map(skipped, &elem(&1, 0)), skipped}
  end

  @doc """
  The tasks of `changes` a run can take now, the one answer the watch's pick
  and the runner read (`coding-loop/FR-10400`): `{take, held}`, each held task
  as `{task, reason, by}`. `by` is `:skip` (`pick/3` skips it), `{:park, run}`
  (a waiting run holds its change), `{:run, run}` (a waiting run holds the
  task), `{:wait, on}` (its last stop waits on a task or a change unmet at
  `:base`, else at `tree`'s `HEAD`) or `:behind` (an earlier task's wait holds
  it). `root` is the store's repository, `tree` the checkout read; `opts` go
  to `pick/3`, `:line` defaulting to `changes`.
  """
  @spec takeable(Path.t(), Path.t(), [String.t()], keyword()) ::
          {[map()], [{map(), String.t(), term()}]}
  def takeable(root, tree, changes, opts \\ []) do
    opts =
      opts
      |> Keyword.put_new(:line, changes)
      |> Keyword.put_new_lazy(:settings, fn -> Gatehouse.OpenSpec.settings(tree) end)
      |> Keyword.put_new_lazy(:roadmap, fn -> Gatehouse.OpenSpec.Roadmap.build(tree) end)
      |> Keyword.put_new_lazy(:defined, fn -> Ready.defined(tree) end)

    picks = Enum.map(changes, &(opts[:picks][&1] || pick(tree, &1, opts)))
    open = Enum.flat_map(picks, &elem(&1, 0))
    runs = for run <- Lagrange.Loop.Inbox.holding(root), run.change in changes, do: run
    unmet = Lagrange.Loop.Blocked.unmet(root, tree, opts[:base] || "HEAD", open)
    held(open, Enum.flat_map(picks, &elem(&1, 1)), runs, unmet)
  end

  @doc """
  `takeable/4` over its facts: the picked `open` tasks and the `skipped` ones,
  the waiting `runs` and the `unmet` waits by `{change, task}`.
  """
  @spec held([map()], [{map(), String.t()}], [struct()], map()) ::
          {[map()], [{map(), String.t(), term()}]}
  def held(open, skipped, runs, unmet) do
    {parked, open} = parked(open, runs)
    {waited, open} = Enum.split_with(open, &Map.has_key?(unmet, {&1.change, &1.id}))

    waits =
      for t <- waited, hold = unmet[{t.change, t.id}] do
        {t, "waits on #{hold}, unmet at the base, as its last stop named", {:wait, on(hold)}}
      end

    holds = Enum.group_by(waits, &elem(&1, 0).change, fn {t, _, {:wait, on}} -> {t.id, on} end)
    {behind, take} = Enum.split_with(open, &behind?(&1, holds[&1.change]))

    {take,
     for({t, reason} <- skipped, do: {t, reason, :skip}) ++
       parked ++
       waits ++
       for(t <- behind, do: {t, "an earlier task of #{t.change} holds on a wait", :behind})}
  end

  defp on("after:" <> on), do: on |> String.split(" ") |> List.last()
  defp on(_change), do: :change

  # `coding-loop/FR-363`, `coding-loop/FR-10234`: a waiting run with an ask, or
  # one on every open task of its change, holds the change; else its task alone.
  defp parked(open, runs) do
    own = Enum.group_by(runs, &{&1.change, &1.task})

    by =
      for {change, mine} <- Enum.group_by(open, & &1.change),
          held = Enum.flat_map(mine, &Map.get(own, {change, &1.id}, [])),
          held != [],
          reduce: %{} do
        acc ->
          park =
            Enum.find(held, &is_binary(&1.ask)) ||
              if length(Enum.uniq_by(held, & &1.task)) == length(mine), do: hd(held)

          if park,
            do: Enum.reduce(mine, acc, &Map.put(&2, {change, &1.id}, {:park, park})),
            else: Enum.reduce(held, acc, &Map.put(&2, {change, &1.task}, {:run, &1}))
      end

    {parked, open} = Enum.split_with(open, &Map.has_key?(by, {&1.change, &1.id}))

    {for(
       t <- parked,
       {_, run} = hold = by[{t.change, t.id}],
       do: {t, "waits on #{String.slice(run.id, 0, 8)}", hold}
     ), open}
  end

  @doc """
  Whether a wait in `holds`, `{blocked task, on}` of `task`'s change, holds
  `task` (`coding-loop/FR-1984`): a wait on a change holds every task, a wait
  on a task one naming the waited or the blocked task or following the
  blocked one in its numbered group.
  """
  @spec behind?(map(), [{String.t(), String.t() | :change}] | nil) :: boolean()
  def behind?(_task, nil), do: false

  def behind?(task, holds) do
    Enum.any?(holds, fn
      {_blocked, :change} ->
        true

      {blocked, on} ->
        names?(task.text, on) or names?(task.text, blocked) or group(task.id) == group(blocked)
    end)
  end

  defp names?(text, id) when is_binary(text),
    do: Regex.match?(~r/(?<![\d.])#{Regex.escape(id)}(?![\d])/, text)

  defp names?(_text, _id), do: false

  # A task naming an earlier open task this run does not take waits on it (`coding-loop/FR-10400`).
  defp unrun_waits(all, run) do
    ids = MapSet.new(run, & &1.id)

    unrun =
      for t <- all,
          t.box != :ticked and is_binary(t.id) and not Parser.deferred?(t),
          not MapSet.member?(ids, t.id),
          not Enum.any?(ids, &String.starts_with?(&1, t.id <> ".")),
          into: %{},
          do: {t.id, t.line}

    {skipped, _unrun} =
      Enum.flat_map_reduce(run, unrun, fn t, unrun ->
        case Enum.find(Lagrange.Loop.Schedule.named(t), &(Map.get(unrun, &1, t.line) < t.line)) do
          nil ->
            {[], unrun}

          on ->
            {[{t, "waits on after:#{on}, an open task this run does not take"}],
             Map.put(unrun, t.id, t.line)}
        end
      end)

    skipped
  end

  # A task an open SCR names holds the later open tasks of its group (`coding-loop/FR-2173`).
  defp group_holds(tasks, unready) do
    scr = for t <- tasks, Map.has_key?(unready, t.id), scr?(unready[t.id]), do: t

    for t <- scr,
        later <- tasks,
        later.line > t.line,
        group(later.id) == group(t.id),
        into: %{},
        do: {later.id, "held behind #{t.id}, " <> unready[t.id]}
  end

  defp scr?(reason), do: String.starts_with?(reason, "an open SCR names it")
  defp group(id), do: id |> String.split(".") |> hd()

  defp held_reason(deps),
    do:
      "held by its dependency " <>
        Enum.map_join(deps, "; ", fn {dep, why} -> "#{dep}, which #{why || "has not landed"}" end)

  defp marked(tasks, marks) do
    {reasons, _behind} =
      Enum.flat_map_reduce(tasks, nil, fn t, behind ->
        case {behind, marks[t.id]} do
          {nil, {"hold", reason, at}} -> {[{t.id, "held by its marker#{at}: #{reason}"}], t.id}
          {nil, {"skip", reason, at}} -> {[{t.id, "skipped by its marker#{at}: #{reason}"}], nil}
          {nil, nil} -> {[], nil}
          {hold, _} -> {[{t.id, "behind the hold of #{hold}"}], hold}
        end
      end)

    Map.new(reasons)
  end

  defp marks(tasks, at) do
    for t <- tasks,
        is_binary(t.id),
        kind = Enum.find(["hold", "skip"], &Map.has_key?(t.markers, &1)),
        into: %{},
        do: {t.id, {kind, t.markers[kind], at}}
  end

  defp base_tasks(_root, _change, nil), do: []

  defp base_tasks(root, change, base) do
    case Lagrange.Loop.Git.run(root, ["show", "#{base}:openspec/changes/#{change}/tasks.md"]) do
      {:ok, text} -> Parser.parse(text)
      {:error, _} -> []
    end
  end

  @doc "Whether the loop starts a run for `task`."
  @spec runnable?(map()) :: boolean()
  def runnable?(task),
    do:
      task.box == :open and is_binary(task.id) and not Map.has_key?(task.markers, "operator") and
        not Parser.deferred?(task)

  @doc "Ticks task `id` in `change`'s `tasks.md` under `root`; ticking a ticked task changes nothing."
  @spec tick(Path.t(), String.t(), String.t()) :: :ok
  def tick(root, change, id) do
    path = file(root, change)

    body =
      path
      |> File.read!()
      |> String.split("\n")
      |> Enum.map(fn line ->
        case Parser.line(line) do
          %{id: ^id, box: :open} -> String.replace(line, "- [ ]", "- [x]", global: false)
          _ -> line
        end
      end)
      |> Enum.join("\n")

    File.write!(path, body)
  end

  @doc "The blast radius `change`'s `.openspec.yaml` names, `:coupled` when it names none."
  @spec radius(Path.t(), String.t()) :: :contained | :coupled | :critical
  def radius(root, change) do
    path = Path.join([root, "openspec", "changes", change, ".openspec.yaml"])

    with {:ok, body} <- File.read(path),
         {:ok, %{"blast_radius" => r}} when r in ~w(contained coupled critical) <-
           YamlElixir.read_from_string(body) do
      String.to_existing_atom(r)
    else
      _ -> :coupled
    end
  end

  @doc "The stream `change`'s `.openspec.yaml` names, the change itself when it names none."
  @spec stream(Path.t(), String.t()) :: String.t()
  def stream(root, change) do
    key(root, change, "stream") || change
  end

  @doc "The level `change`'s `.openspec.yaml` names, or `nil`."
  @spec level(Path.t(), String.t()) :: String.t() | nil
  def level(root, change), do: key(root, change, "level")

  @doc "The priority `change`'s `.openspec.yaml` names, or `nil`."
  @spec priority(Path.t(), String.t()) :: integer() | nil
  def priority(root, change) do
    case key(root, change, "priority") do
      nil -> nil
      text -> with {n, ""} <- Integer.parse(text), do: n, else: (_ -> nil)
    end
  end

  defp key(root, change, key) do
    path = Path.join([root, "openspec", "changes", change, ".openspec.yaml"])

    with {:ok, body} <- File.read(path),
         {:ok, %{^key => name}} when is_integer(name) or (is_binary(name) and name != "") <-
           YamlElixir.read_from_string(body) do
      to_string(name)
    else
      _ -> nil
    end
  end

  defp attended(task, markers) do
    if Map.has_key?(task.markers, "person") or Parser.person?(task) or
         String.contains?(task.text, "(attended") or
         Enum.any?(markers, &String.contains?(task.text, &1)),
       do: "attended: a person does this task, not the unattended loop"
  end

  defp read(path) do
    case Gatehouse.SourceCache.read(path) do
      {:ok, body} -> body
      {:error, _} -> nil
    end
  end

  defp enrich(task, change, contract) do
    paths = Parser.paths(task.text)

    ids = for [_, id] <- Regex.scan(@scenario, task.text), do: id
    scenarios = Enum.filter(contract, fn s -> Enum.any?(ids, &covers?(&1, s["id"])) end)

    estimate =
      case Integer.parse(Map.get(task.markers, "tokens", "")) do
        {n, _} -> n
        :error -> nil
      end

    Map.merge(task, %{
      change: change,
      estimate: estimate,
      paths: Enum.uniq(paths ++ Enum.flat_map(scenarios, &List.wrap(&1["test"]))),
      apps: scenarios |> Enum.flat_map(&List.wrap(&1["app"])) |> Enum.uniq()
    })
  end

  defp covers?(id, scenario) when is_binary(scenario),
    do: scenario == id or String.starts_with?(scenario, id <> "/")

  defp covers?(_id, _scenario), do: false

  @doc """
  Whether `change` has a contract (`coding-loop/FR-807`): `:present` when
  its `contract.yaml` exists, else `:none_skip_specs` when its metadata
  sets `skip_specs: true`, else `:none`.
  """
  @spec contract_state(Path.t(), String.t()) :: :present | :none | :none_skip_specs
  def contract_state(root, change) do
    dir = Path.join([root, "openspec", "changes", change])

    cond do
      File.regular?(Path.join(dir, "contract.yaml")) ->
        :present

      skip_specs?(Path.join(dir, ".openspec.yaml")) ->
        :none_skip_specs

      true ->
        :none
    end
  end

  defp skip_specs?(path) do
    with {:ok, body} <- File.read(path),
         {:ok, %{"skip_specs" => skip}} <- YamlElixir.read_from_string(body),
         do: skip in [true, "true"],
         else: (_ -> false)
  end

  @doc "The resources `change`'s contract declares; none without a contract."
  @spec resources(Path.t(), String.t()) :: [term()]
  def resources(root, change) do
    path = Path.join([root, "openspec", "changes", change, "contract.yaml"])

    with {:ok, body} <- File.read(path),
         {:ok, %{"resources" => resources}} when is_list(resources) <-
           Gatehouse.OpenSpec.Contract.yaml(body) do
      resources
    else
      _ -> []
    end
  end

  defp contract(root, change) do
    path = Path.join([root, "openspec", "changes", change, "contract.yaml"])

    with {:ok, body} <- Gatehouse.SourceCache.read(path),
         {:ok, %{"scenarios" => scenarios}} when is_list(scenarios) <-
           Gatehouse.OpenSpec.Contract.yaml(body) do
      scenarios
    else
      _ -> []
    end
  end
end
