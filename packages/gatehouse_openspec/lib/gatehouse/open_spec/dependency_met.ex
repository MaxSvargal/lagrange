defmodule Gatehouse.OpenSpec.DependencyMet do
  @moduledoc """
  Whether a dependency between two open changes is met
  (`verification/FR-1293`): it has tasks and none left open that writes
  behaviour (`tail?/1`, `verification/FR-9123`), or the dependent cites an
  anchor of it and every cited anchor has landed.

  An anchor is a requirement id the delta adds or modifies, or a contract
  `resources:` module; a change cites it when its proposal, design, tasks
  or delta names it. A cited id has landed when a task of the dependency
  names it and every task that does and is not deferred is ticked, an open
  task of the tail left out; a cited module, when
  `ScenarioLinks.definitions/3` finds it. Names match whole: `FR-90`
  is not named by `FR-900` nor `App.Ledger` by `App.Ledger.Entry`,
  while `FR-90/S2` and `App.Ledger.post/2` name them. Nothing is
  compiled; sources are read only when a cited module decides.
  `held/4` says which open tasks of a dependent an unmet dependency holds
  (`verification/FR-9123`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.SourceCache
  alias Gatehouse.OpenSpec.{Contract, Ids, Metadata, ScenarioLinks, Tasks, Tier, Tree}

  @type anchors :: %{ids: [String.t()], modules: [String.t()]}
  @type verdict :: :met | {:unmet, String.t()}

  @doc """
  The verdict of each `{change, dependency}` pair, both open changes of
  `tree`: `:met`, or `{:unmet, reason}`, the reason naming each cited
  anchor not landed and the open task naming it, or "has not landed" when
  nothing is cited.
  """
  @spec verdicts(Tree.t(), [{String.t(), String.t()}], keyword() | nil) :: %{
          {String.t(), String.t()} => verdict()
        }
  def verdicts(%Tree{} = tree, pairs, settings \\ nil) do
    by_id = Map.new(tree.changes, &{&1.id, &1})
    settings = settings || Gatehouse.OpenSpec.settings(tree.root)
    deps = pairs |> Enum.map(&elem(&1, 1)) |> Enum.uniq()
    tasks = Map.new(deps, &{&1, Tasks.parse(by_id[&1].tasks)})

    open = for dep <- deps, not settled?(tasks[dep]), do: dep
    anchors = Map.new(open, &{&1, anchors(tree, by_id[&1], settings)})

    texts =
      for({change, dep} <- pairs, Map.has_key?(anchors, dep), uniq: true, do: change)
      |> Map.new(&{&1, text(tree, by_id[&1])})

    staged =
      Map.new(pairs, fn {change, dep} = pair ->
        case anchors do
          %{^dep => of_dep} -> {pair, {cited_in(texts[change], of_dep), dep}}
          _ -> {pair, :met}
        end
      end)

    defined =
      case for({_, {%{modules: [_ | _]}, _}} <- staged, do: true) do
        [] -> MapSet.new()
        _ -> defined(tree.root, settings)
      end

    Map.new(staged, fn
      {pair, :met} -> {pair, :met}
      {pair, {cited, dep}} -> {pair, verdict(cited, tasks[dep], defined, anchors[dep].ids)}
    end)
  end

  @doc "Whether `tasks`, parsed from a change's `tasks.md`, hold at least one task and every one is ticked or deferred."
  @spec finished?([Tasks.task()]) :: boolean()
  def finished?(tasks),
    do: tasks != [] and Enum.all?(tasks, &(&1.box == :ticked or Tasks.deferred?(&1)))

  @doc """
  Whether `task`, when open, writes no behaviour a dependent could need, by
  its own mark (`verification/FR-9123`): `{later:}`, `{person:}`, or
  `{no-behavior: REASON}` in any spelling `Gatehouse.OpenSpec.Tier` reads.
  """
  @spec tail?(Tasks.task()) :: boolean()
  def tail?(task),
    do:
      Tasks.deferred?(task) or Map.has_key?(task.markers, "person") or
        Tier.no_behavior(task.text) not in [nil, ""]

  # Every task ticked or of the tail: nothing is left that a dependent waits for.
  defp settled?(tasks), do: tasks != [] and Enum.all?(tasks, &(&1.box == :ticked or tail?(&1)))

  @doc "The anchors of `change`: the ids its delta adds or modifies and its contract's `resources:` modules."
  @spec anchors(Tree.t(), Tree.change(), keyword()) :: anchors()
  def anchors(%Tree{} = tree, change, settings) do
    ids = for {_cap, _path, body} <- change.deltas, id <- Ids.anchor_ids(body), uniq: true, do: id

    modules =
      for name <- ["contract.yaml" | List.wrap(settings[:proposed_contract])],
          {:ok, text} <- [SourceCache.read(Path.join([tree.root, change.dir, name]))],
          {:ok, contract} <- [Contract.parse(text)],
          %{"module" => module} <- List.wrap(contract.keys["resources"]),
          is_binary(module),
          uniq: true,
          do: module

    %{ids: ids, modules: modules}
  end

  @doc "The anchors among `anchors` that `change`'s proposal, design, tasks or delta names."
  @spec cited(Tree.t(), Tree.change(), anchors()) :: anchors()
  def cited(%Tree{} = tree, change, anchors), do: cited_in(text(tree, change), anchors)

  defp cited_in(text, anchors) do
    %{
      ids: Enum.filter(anchors.ids, &names_id?(text, &1)),
      modules: Enum.filter(anchors.modules, &names_module?(text, &1))
    }
  end

  @doc """
  Each `depends_on` edge of `tree` from a change to an open change that
  is not backed (`verification/FR-1294`): the dependent cites no anchor of
  the dependency, and its `proposal.md` does not name the dependency.
  """
  @spec unbacked(Tree.t(), keyword()) :: [
          %{change: Tree.change(), dependency: String.t(), anchors: anchors()}
        ]
  def unbacked(%Tree{} = tree, settings) do
    by_id = Map.new(tree.changes, &{&1.id, &1})

    for change <- tree.changes,
        dep <- Metadata.names(change.metadata, "depends_on"),
        target = by_id[dep],
        target != nil and dep != change.id,
        anchors = anchors(tree, target, settings),
        cited(tree, change, anchors) == %{ids: [], modules: []},
        not names_change?(tree, change, dep) do
      %{change: change, dependency: dep, anchors: anchors}
    end
  end

  @module ~r/`([A-Z][A-Za-z0-9_]*(?:\.[A-Z][A-Za-z0-9_]*)+)[^`]*`/

  @doc """
  The open numbered tasks of `change` that its unmet dependencies `deps`
  hold (`verification/FR-9123`), each with the dependencies that hold it.
  A task is held by a dependency when either side's write set is unknown
  (the task, or an open task of the dependency, names no path, or the
  dependency has no task), when the task names the dependency's id,
  an anchor of it, a path an open task of it names or a module an open
  task of it names in backticks, or when one of the two paths is a
  directory holding the other. An open task of the dependency's tail
  (`tail?/1`) holds nothing. Every other open task is free of it.
  """
  @spec held(Tree.t(), Tree.change(), [String.t()], keyword()) :: %{String.t() => [String.t()]}
  def held(%Tree{} = tree, change, deps, settings) do
    by_id = Map.new(tree.changes, &{&1.id, &1})
    marks = Map.new(deps, &{&1, marks(tree, by_id[&1], settings)})

    for task <- Tasks.parse(change.tasks),
        task.box == :open and is_binary(task.id),
        holders = Enum.filter(deps, &holds?(task, &1, marks[&1])),
        holders != [],
        into: %{},
        do: {task.id, holders}
  end

  defp marks(_tree, nil, _settings), do: :unknown

  defp marks(tree, dep, settings) do
    tasks = Tasks.parse(dep.tasks)
    open = Enum.reject(tasks, &(&1.box == :ticked or tail?(&1)))
    paths = Enum.map(open, &Tasks.paths(&1.text))

    if tasks == [] or [] in paths,
      do: :unknown,
      else: %{
        id: dep.id,
        anchors: anchors(tree, dep, settings),
        paths: Enum.concat(paths),
        modules: for(t <- open, [_, m] <- Regex.scan(@module, t.text), uniq: true, do: m)
      }
  end

  defp holds?(_task, _dep, :unknown), do: true

  defp holds?(task, _dep, marks) do
    mine = Tasks.paths(task.text)

    mine == [] or Regex.match?(~r/(?<![\w\/-])#{Regex.escape(marks.id)}(?![\w\/-])/, task.text) or
      cited_in(task.text, marks.anchors) != %{ids: [], modules: []} or
      Enum.any?(marks.modules, &names_module?(task.text, &1)) or
      Enum.any?(mine, fn p -> Enum.any?(marks.paths, &same_path?(p, &1)) end)
  end

  defp same_path?(a, b),
    do: a == b or under?(a, b) or under?(b, a)

  defp under?(path, dir), do: String.ends_with?(dir, "/") and String.starts_with?(path, dir)

  defp names_change?(tree, change, dep) do
    case File.read(Path.join([tree.root, change.dir, "proposal.md"])) do
      {:ok, text} -> Regex.match?(~r/(?<![\w\/-])#{Regex.escape(dep)}(?![\w\/-])/, text)
      _ -> false
    end
  end

  defp verdict(%{ids: [], modules: []}, _tasks, _defined, _ids), do: {:unmet, "has not landed"}

  defp verdict(cited, tasks, defined, ids) do
    missing =
      Enum.flat_map(cited.ids, &id_missing(&1, tasks, ids)) ++
        for module <- cited.modules,
            not MapSet.member?(defined, module),
            do: "`#{module}`, which the tree does not define"

    case missing do
      [] -> :met
      _ -> {:unmet, "cites " <> Enum.join(missing, "; ")}
    end
  end

  defp id_missing(id, tasks, ids) do
    naming =
      for t <- tasks,
          names_id?(t.text, id) or short_names?(t.text, id, ids),
          t.box == :ticked or Tasks.deferred?(t) or not tail?(t),
          do: t

    open =
      for task <- naming,
          task.box != :ticked and not Tasks.deferred?(task),
          do: task.id || "on line #{task.line}"

    cond do
      naming == [] and Enum.any?(tasks, &ambiguous?(&1.text, id, ids)) ->
        ["`#{id}`, which a task of it cites in a short form that is ambiguous"]

      naming == [] ->
        ["`#{id}`, which no task of it names"]

      open == [] ->
        []

      true ->
        ["`#{id}`, open in task #{Enum.join(open, ", ")}"]
    end
  end

  defp text(tree, change) do
    files =
      for name <- ["proposal.md", "design.md"],
          {:ok, body} <- [SourceCache.read(Path.join([tree.root, change.dir, name]))],
          do: body

    Enum.join(files ++ [change.tasks || ""] ++ Enum.map(change.deltas, &elem(&1, 2)), "\n")
  end

  # A short citation `FR-N` names the id when exactly one capability of the
  # change defines that FR.
  defp short_names?(text, id, ids), do: short_cited?(text, id) and unique_short?(id, ids)

  defp ambiguous?(text, id, ids), do: short_cited?(text, id) and not unique_short?(id, ids)

  defp short_cited?(text, id) do
    short = id |> String.split("/") |> List.last()

    String.contains?(text, short) and
      Regex.match?(~r/(?<![\w\/-])#{Regex.escape(short)}(?![0-9A-Za-z])/, text)
  end

  defp unique_short?(id, ids) do
    short = "/" <> (id |> String.split("/") |> List.last())
    Enum.count(ids, &String.ends_with?(&1, short)) == 1
  end

  # A text that does not hold the name cannot name it: the substring test
  # spares compiling a pattern for each of the many anchors no text cites.
  defp names_id?(text, id),
    do:
      String.contains?(text, id) and
        Regex.match?(~r/(?<![A-Za-z0-9\/-])#{Regex.escape(id)}(?![0-9A-Za-z])/, text)

  defp names_module?(text, module),
    do:
      String.contains?(text, module) and
        Regex.match?(~r/(?<![\w.])#{Regex.escape(module)}(?!\w|\.[A-Z])/, text)

  @doc "The exact names of the modules the source directories under `root` define."
  @spec defined(Path.t(), keyword()) :: MapSet.t(String.t())
  def defined(root, settings) do
    cache? = Path.expand(root) == Path.expand(Gatehouse.Config.root())
    root |> ScenarioLinks.definitions(cache?, settings) |> Map.keys() |> MapSet.new()
  end
end
