defmodule Gatehouse.OpenSpec.Roadmap do
  @moduledoc """
  The roadmap derived from change metadata (`verification/FR-1011`):
  `build/2` reads every open change and the archive index, `render/2`
  prints it as text, JSON or a markdown table, and nothing is written.

  Wave 0 holds the open changes whose dependencies are all met
  (`verification/FR-1293`, read by `Gatehouse.OpenSpec.DependencyMet`);
  wave n those whose latest unmet dependency is in wave n-1. A change in a
  cycle of unmet dependencies, or depending on one, is in no wave. A
  dependency names a change by its id, or, when it is a number, the change
  whose id starts with that number and `-`. `rule: :archived` reads a
  dependency as met only when it is archived.

  A change whose metadata sets `deferred: WHEN` is in state `:deferred`,
  listed under `deferred:` with its dependents, and a dependency on it that
  is not met waits "is deferred until WHEN" (`verification/FR-9168`). A
  row counts its tasks without those deferred by `{later:}`, and gives
  their count apart (`verification/FR-9167`).

  A dependency not met on a change the person holds (`hold_by:` any word but
  `orchestrator`, as `Lagrange.Loop.FileHold` reads it) as a scope deferral
  (`hold_kind: scope`, or, with no `hold_kind:`, a `hold:` saying "deferred
  to v", "not needed for release", "отложено владельцем" or "не нужно для
  релиза") holds neither the dependent's state nor its wave: the row gives
  it under `starts_without` with the hold, and only the dependent's tasks
  that name it are held (`verification/FR-10634`).

  `planned?/3` and `maintenance?/3` say once, for every command that
  asks, whether a draft is planned and whether it is maintenance.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{ArchiveIndex, DependencyMet, Metadata, Tree}

  @type state :: :to_plan | :awaiting_approval | :startable | :waiting | :deferred
  @type t :: %{
          changes: [map()],
          archived: [String.t()],
          waves: [%{wave: non_neg_integer(), changes: [String.t()]}],
          unwaved: [String.t()],
          milestones: [map()],
          cycles: [[String.t()]],
          dangling: [{String.t(), String.t()}],
          deferred: [%{id: String.t(), until: String.t(), dependents: [String.t()]}]
        }

  @doc """
  The roadmap of the tree under `root`; `opts` are those of `graph/3` (`rule:`,
  `without:`) and `tree:`, a tree already loaded from `root` and `settings`
  that is used as given (`coding-loop/FR-1581`).
  """
  @spec build(Path.t(), keyword() | nil, keyword()) :: t()
  def build(root, settings \\ nil, opts \\ []) do
    settings = settings || Gatehouse.OpenSpec.settings(root)
    {tree, opts} = Keyword.pop_lazy(opts, :tree, fn -> Tree.load(root, settings) end)
    archived = ArchiveIndex.changes(root)
    graph = graph(tree, archived, Keyword.put(opts, :settings, settings))
    waves = waves(graph)

    changes = for change <- tree.changes, do: row(root, tree, change, settings, graph, waves)

    %{
      changes: changes,
      archived: archived,
      waves: wave_rows(changes),
      unwaved: for(change <- changes, change.wave == nil, do: change.id),
      milestones: milestones(settings[:milestones], tree, graph),
      cycles: cycles(graph),
      dangling: graph.dangling,
      deferred: deferred(changes)
    }
  end

  @doc """
  The planned drafts under `root` that wait for an approval, by their own
  files: no dependency is read (`coding-loop/FR-12418`).
  """
  @spec awaiting(Path.t(), keyword()) :: [Tree.change()]
  def awaiting(root, settings) do
    for change <- Tree.changes(root, settings),
        state(root, change, settings, []) == :awaiting_approval,
        do: change
  end

  defp row(root, tree, change, settings, graph, waves) do
    unmet = graph.unmet[change.id]
    meta = change.metadata

    {later, tasks} =
      change.tasks
      |> Gatehouse.OpenSpec.Tasks.parse()
      |> Enum.split_with(&Gatehouse.OpenSpec.Tasks.deferred?/1)

    without = graph.starts_without[change.id]

    held =
      Map.merge(
        if(unmet == [], do: %{}, else: DependencyMet.held(tree, change, unmet, settings)),
        naming(tasks, Map.keys(without)),
        fn _task, deps, named -> Enum.uniq(deps ++ named) end
      )

    %{
      id: change.id,
      status: Metadata.text(meta, "status"),
      state: state(root, change, settings, unmet),
      wave: waves[change.id],
      depends_on: Metadata.names(meta, "depends_on"),
      open_dependencies: graph.open[change.id],
      unmet_dependencies: unmet,
      waiting_reasons: graph.reasons[change.id],
      starts_without: without,
      held: held,
      free:
        for(t <- tasks, t.box == :open and is_binary(t.id), not is_map_key(held, t.id), do: t.id),
      tasks: %{
        ticked: Enum.count(tasks, &(&1.box == :ticked)),
        total: length(tasks),
        deferred: length(later)
      },
      deferred: deferred_until(change),
      priority: priority(meta),
      radius: Metadata.text(meta, "blast_radius"),
      stream: Metadata.text(meta, "stream"),
      exclusive: Metadata.text(meta, "exclusive") == "true",
      milestone: Metadata.text(meta, "milestone"),
      origin: Metadata.text(meta, "origin"),
      maintenance: maintenance?(root, change, settings),
      proposal: Path.join(change.dir, "proposal.md")
    }
  end

  defp naming(_tasks, []), do: %{}

  defp naming(tasks, deps) do
    for task <- tasks,
        task.box == :open and is_binary(task.id),
        named = Enum.filter(deps, &names?(task.text, &1)),
        named != [],
        into: %{},
        do: {task.id, named}
  end

  defp names?(text, id), do: Regex.match?(~r/(?<![\w\/-])#{Regex.escape(id)}(?![\w\/-])/, text)

  @scope ~r/deferred to v|not needed for release|отложено владельцем|не нужно для релиза/iu

  defp owner_deferral(meta) do
    hold = Metadata.text(meta, "hold")
    kind = Metadata.text(meta, "hold_kind")

    if hold not in [nil, ""] and Metadata.text(meta, "hold_by") != "orchestrator" and
         (kind == "scope" or (kind in [nil, ""] and Regex.match?(@scope, hold))),
       do: hold
  end

  defp priority(meta) do
    case Integer.parse(Metadata.text(meta, "priority") || "") do
      {n, ""} -> n
      _ -> nil
    end
  end

  defp deferred(changes) do
    for %{state: :deferred} = row <- changes do
      dependents = for c <- changes, row.id in c.unmet_dependencies, do: c.id
      %{id: row.id, until: row.deferred, dependents: dependents}
    end
  end

  defp wave_rows(changes) do
    for(
      {wave, ids} <- changes |> Enum.filter(& &1.wave) |> Enum.group_by(& &1.wave, & &1.id),
      do: %{wave: wave, changes: Enum.sort(ids)}
    )
    |> Enum.sort_by(& &1.wave)
  end

  @doc """
  The dependency graph of `tree`: `open` maps each open change to the open
  changes it depends on, `unmet` to those of them not met
  (`verification/FR-1293`) but those the person defers by scope,
  `starts_without` to those with their hold (`verification/FR-10634`),
  `reasons` to each one's reason, and `dangling` lists each `{change,
  dependency}` that names no open or archived change. `opts`: `settings:`,
  `rule: :archived` to read every open dependency as unmet, a scope
  deferral too, and `without:`, the `{change, dependency}` edges to leave out.
  """
  @spec graph(Tree.t(), [String.t()], keyword()) :: %{
          open: %{String.t() => [String.t()]},
          unmet: %{String.t() => [String.t()]},
          starts_without: %{String.t() => %{String.t() => String.t()}},
          reasons: %{String.t() => %{String.t() => String.t()}},
          dangling: [{String.t(), String.t()}]
        }
  def graph(%Tree{} = tree, archived, opts \\ []) do
    ids = Enum.map(tree.changes, & &1.id)

    without = MapSet.new(opts[:without] || [])

    resolved =
      for change <- tree.changes,
          dep <- Metadata.names(change.metadata, "depends_on"),
          not MapSet.member?(without, {change.id, dep}),
          do: {change.id, dep, resolve(dep, ids, archived)}

    open =
      Map.new(ids, fn id ->
        {id, for({^id, _dep, {:open, to}} <- resolved, do: to) |> Enum.uniq() |> Enum.sort()}
      end)

    pairs = for {id, deps} <- open, dep <- deps, do: {id, dep}

    verdicts =
      case opts[:rule] do
        :archived -> Map.new(pairs, &{&1, {:unmet, "is not archived"}})
        _ -> DependencyMet.verdicts(tree, pairs, opts[:settings])
      end

    deferred = for c <- tree.changes, until = deferred_until(c), into: %{}, do: {c.id, until}

    owner =
      if opts[:rule] == :archived,
        do: %{},
        else:
          for(c <- tree.changes, hold = owner_deferral(c.metadata), into: %{}, do: {c.id, hold})

    reasons =
      Map.new(open, fn {id, deps} ->
        {id,
         for(
           dep <- deps,
           {:unmet, why} <- [verdicts[{id, dep}]],
           into: %{},
           do:
             {dep,
              cond do
                hold = owner[dep] -> "is deferred by the owner, #{hold}"
                until = deferred[dep] -> "is deferred until #{until}"
                true -> why
              end}
         )}
      end)

    %{
      open: open,
      unmet:
        Map.new(open, fn {id, deps} ->
          {id, Enum.filter(deps, &(reasons[id][&1] && not is_map_key(owner, &1)))}
        end),
      starts_without:
        Map.new(reasons, fn {id, deps} -> {id, Map.take(owner, Map.keys(deps))} end),
      reasons: reasons,
      dangling: for({id, dep, :dangling} <- resolved, do: {id, dep})
    }
  end

  defp resolve(dep, ids, archived) do
    cond do
      dep in ids -> {:open, dep}
      dep in archived -> :archived
      not Regex.match?(~r/\A\d+\z/, dep) -> :dangling
      id = Enum.find(ids, &String.starts_with?(&1, dep <> "-")) -> {:open, id}
      Enum.any?(archived, &String.starts_with?(&1, dep <> "-")) -> :archived
      true -> :dangling
    end
  end

  defp waves(graph) do
    graph.open
    |> Map.keys()
    |> Enum.sort()
    |> Enum.reduce(%{}, fn id, done -> elem(wave(id, graph, done, []), 1) end)
  end

  defp wave(id, graph, done, stack) do
    cond do
      Map.has_key?(done, id) ->
        {done[id], done}

      id in stack ->
        {nil, done}

      true ->
        {child_waves, done} =
          Enum.map_reduce(graph.unmet[id], done, &wave(&1, graph, &2, [id | stack]))

        wave =
          cond do
            nil in child_waves -> nil
            child_waves == [] -> 0
            true -> Enum.max(child_waves) + 1
          end

        {wave, Map.put(done, id, wave)}
    end
  end

  @doc "Each cycle of `graph`'s open dependencies, its changes in order from the least."
  @spec cycles(map()) :: [[String.t()]]
  def cycles(graph) do
    graph.open
    |> Map.keys()
    |> Enum.sort()
    |> Enum.flat_map(&walk(&1, graph, []))
    |> Enum.map(&rotate/1)
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp walk(id, graph, path) do
    case Enum.find_index(path, &(&1 == id)) do
      nil -> Enum.flat_map(graph.open[id], &walk(&1, graph, path ++ [id]))
      at -> [Enum.drop(path, at)]
    end
  end

  defp rotate(cycle) do
    at = Enum.find_index(cycle, &(&1 == Enum.min(cycle)))
    Enum.drop(cycle, at) ++ Enum.take(cycle, at)
  end

  defp state(root, %{metadata: metadata} = change, settings, unmet) do
    cond do
      deferred_until(change) ->
        :deferred

      Metadata.text(metadata, "status") in [nil, "draft"] ->
        if planned?(root, change, settings), do: :awaiting_approval, else: :to_plan

      unmet == [] ->
        :startable

      true ->
        :waiting
    end
  end

  defp milestones(milestones, tree, graph) do
    for {name, text} <- milestones || [] do
      name = to_string(name)

      marked =
        for change <- tree.changes,
            Metadata.text(change.metadata, "milestone") == name,
            do: change.id

      waiting = marked |> closure(graph, MapSet.new()) |> Enum.sort()
      %{name: name, text: text, reached: waiting == [], waiting_on: waiting}
    end
  end

  @doc "The open changes `id` reaches through `graph`'s open dependencies, `id` left out unless a cycle returns to it."
  @spec reachable(map(), String.t()) :: MapSet.t(String.t())
  def reachable(graph, id),
    do: (graph.open[id] || []) |> closure(graph, MapSet.new()) |> MapSet.new()

  defp closure([], _graph, seen), do: MapSet.to_list(seen)

  defp closure([id | rest], graph, seen) do
    if MapSet.member?(seen, id),
      do: closure(rest, graph, seen),
      else: closure(graph.open[id] ++ rest, graph, MapSet.put(seen, id))
  end

  @doc "`roadmap` as `:text`, `:json` or `:markdown`."
  @spec render(t(), :text | :json | :markdown) :: String.t()
  def render(roadmap, :json) do
    roadmap
    |> Map.update!(:dangling, fn pairs -> for {id, dep} <- pairs, do: [id, dep] end)
    |> JSON.encode!()
  end

  def render(roadmap, :text) do
    by_id = Map.new(roadmap.changes, &{&1.id, &1})

    waves =
      for %{wave: wave, changes: ids} <- roadmap.waves do
        "wave #{wave}\n" <> Enum.map_join(ids, "", &("  " <> line(by_id[&1]) <> "\n"))
      end

    unwaved =
      if roadmap.unwaved == [],
        do: [],
        else: [
          "no wave (a dependency cycle)\n" <>
            Enum.map_join(roadmap.unwaved, "", &("  " <> line(by_id[&1]) <> "\n"))
        ]

    archived = [
      "archived: #{if roadmap.archived == [], do: "none", else: Enum.join(roadmap.archived, ", ")}\n"
    ]

    deferred =
      for d <- roadmap.deferred do
        "deferred until #{d.until}: #{d.id}" <>
          if(d.dependents == [], do: "", else: ", waited on by " <> Enum.join(d.dependents, ", ")) <>
          "\n"
      end

    milestones =
      for m <- roadmap.milestones do
        "milestone #{m.name} (#{m.text}): " <>
          if(m.reached, do: "reached", else: "waiting on " <> Enum.join(m.waiting_on, ", ")) <>
          "\n"
      end

    Enum.join(waves ++ unwaved ++ archived ++ deferred ++ milestones)
  end

  def render(roadmap, :markdown) do
    rows =
      for change <- Enum.sort_by(roadmap.changes, &{&1.wave == nil, &1.wave, &1.id}) do
        cells = [
          if(change.wave, do: "#{change.wave}", else: "-"),
          "[#{change.id}](#{change.proposal})",
          label(change),
          change.radius,
          change.stream,
          if(change.exclusive, do: "yes", else: ""),
          change.milestone,
          change.origin
        ]

        "| " <> Enum.map_join(cells, " | ", &(&1 || "")) <> " |\n"
      end

    milestones =
      for m <- roadmap.milestones do
        "| #{m.name} | #{m.text} | " <>
          if(m.reached, do: "reached", else: Enum.join(m.waiting_on, ", ")) <> " |\n"
      end

    "| Wave | Change | State | Radius | Stream | Exclusive | Milestone | Origin |\n" <>
      "| --- | --- | --- | --- | --- | --- | --- | --- |\n" <>
      Enum.join(rows) <>
      if(milestones == [],
        do: "",
        else:
          "\n| Milestone | Reached when | Waiting on |\n| --- | --- | --- |\n" <>
            Enum.join(milestones)
      )
  end

  defp line(change) do
    [
      change.id,
      label(change),
      change.maintenance && "maintenance",
      change.radius && "radius #{change.radius}",
      change.stream && "stream #{change.stream}",
      change.exclusive && "exclusive",
      change.milestone && "milestone #{change.milestone}",
      change.origin && "origin #{change.origin}"
    ]
    |> Enum.filter(& &1)
    |> Enum.join("  ")
  end

  defp label(%{state: :deferred, deferred: until}), do: "deferred until #{until}"
  defp label(%{state: :to_plan}), do: "draft to plan"
  defp label(%{state: :awaiting_approval}), do: "planned, waiting for approval"
  defp label(%{state: :startable, status: status}), do: "#{status}, startable"

  defp label(%{state: :waiting, status: status, unmet_dependencies: deps}),
    do: "#{status}, waiting on #{Enum.join(deps, ", ")}"

  defp deferred_until(change) do
    case Metadata.text(change.metadata, "deferred") do
      "" -> nil
      until -> until
    end
  end

  @doc """
  Whether `change` is planned: it holds `design.md`, `tasks.md` and a
  contract (`contract.yaml`, or the `proposed_contract:` path), or its
  metadata sets `skip_specs: true` and it holds `tasks.md`; and its
  metadata does not read `plan: ready`, which asks for a plan again.
  """
  @spec planned?(Path.t(), Tree.change(), keyword()) :: boolean()
  def planned?(root, change, settings) do
    has? = &File.exists?(Path.join([root, change.dir, &1]))

    artifacts? =
      (has?.("design.md") and has?.("tasks.md") and contract?(root, change, settings)) or
        (flag?(change, "skip_specs") and has?.("tasks.md"))

    artifacts? and Metadata.text(change.metadata, "plan") != "ready"
  end

  @doc """
  Whether `change` is a maintenance draft: planned, with `skip_specs:
  true`, `origin: agent` and `blast_radius: contained`, holding a proposal
  and tasks and no `specs/` folder or contract.
  """
  @spec maintenance?(Path.t(), Tree.change(), keyword()) :: boolean()
  def maintenance?(root, change, settings) do
    has? = &File.exists?(Path.join([root, change.dir, &1]))

    planned?(root, change, settings) and flag?(change, "skip_specs") and
      Metadata.text(change.metadata, "origin") == "agent" and
      Metadata.text(change.metadata, "blast_radius") == "contained" and
      has?.("proposal.md") and has?.("tasks.md") and not has?.("specs") and
      not contract?(root, change, settings)
  end

  defp contract?(root, change, settings) do
    paths = ["contract.yaml" | List.wrap(settings[:proposed_contract])]
    Enum.any?(paths, &File.exists?(Path.join([root, change.dir, &1])))
  end

  defp flag?(change, key), do: Metadata.text(change.metadata, key) == "true"
end
