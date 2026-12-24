defmodule Gatehouse.OpenSpec.Chains do
  @moduledoc """
  The dependency-chain figures of a roadmap (`verification/FR-1295`): the
  open changes by status, the changes waiting on an unmet dependency (every
  open task held, `verification/FR-9123`) and their share in whole
  percent, the approved changes with a free task, the unmet edges, those holding a task and the tasks held, the count at each depth (a change with no
  unmet dependency at depth 1), the longest chain walked back through
  unmet dependencies, the changes with every task ticked that are not
  archived, and the five changes the most changes wait on transitively.
  A deferred change is left out of every figure and listed apart, with the
  deferred tasks of the open changes (`verification/FR-9167`,
  `verification/FR-9168`).
  The roadmap's rule decides what is met; nothing is written but by
  `write/2`, which only lowers the two scalar ceilings of `ceilings/1`.
  """
  @moduledoc tier: :internal

  @type t :: map()

  @ceilings [
    waiting_share: "blocked_share.ceiling",
    longest_chain: "longest_chain.ceiling"
  ]

  @doc """
  The two ceiling files under `root`, by the figure each bounds: the
  `openspec:` section's `chain_ceilings`, each figure it leaves out at its
  default file name in the root.
  """
  @spec ceiling_files(Path.t()) :: keyword(String.t())
  def ceiling_files(root) do
    set = Gatehouse.OpenSpec.settings(root)[:chain_ceilings]
    for {figure, default} <- @ceilings, do: {figure, Keyword.get(set, figure, default)}
  end

  @doc "The ceilings set under `root`, by figure; a missing or unreadable file is `nil`."
  @spec ceilings(Path.t()) :: %{atom() => non_neg_integer() | nil}
  def ceilings(root) do
    Map.new(ceiling_files(root), fn {figure, file} ->
      with {:ok, text} <- File.read(Path.join(root, file)),
           {n, _} <- Integer.parse(String.trim(text)) do
        {figure, n}
      else
        _ -> {figure, nil}
      end
    end)
  end

  @doc "The value of `figure` (`:waiting_share` or `:longest_chain`) in `figures`."
  @spec value(t(), atom()) :: non_neg_integer()
  def value(figures, :waiting_share), do: figures.waiting_share
  def value(figures, :longest_chain), do: figures.longest_chain.length

  @doc """
  Writes each ceiling under `root` that `figures` (under the met rule) is
  below, or that is not set, and keeps every other: a ceiling only falls.
  Returns `{file, before, after}` per ceiling, `before` `nil` when unset.
  """
  @spec write(Path.t(), t()) :: [{String.t(), non_neg_integer() | nil, non_neg_integer()}]
  def write(root, figures) do
    set = ceilings(root)

    for {figure, file} <- ceiling_files(root) do
      now = value(figures, figure)
      before = set[figure]
      kept = if before == nil, do: now, else: min(before, now)
      if kept != before, do: put(Path.join(root, file), kept)
      {file, before, kept}
    end
  end

  defp put(path, n) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "#{n}\n")
  end

  @doc "The line `write/2` prints for one ceiling, beside the figure `now`."
  @spec written({String.t(), non_neg_integer() | nil, non_neg_integer()}, non_neg_integer()) ::
          String.t()
  def written({file, before, kept}, now) do
    name = Path.basename(file)

    cond do
      before == nil -> "#{name}: set to #{kept}"
      kept < before -> "#{name}: #{before} -> #{kept}"
      kept < now -> "#{name}: #{kept}, kept under #{now}"
      true -> "#{name}: #{kept}, unchanged"
    end
  end

  @doc "The figures of `roadmap`, built under `rule` (`:met` or `:archived`)."
  @spec figures(Gatehouse.OpenSpec.Roadmap.t(), :met | :archived) :: t()
  def figures(roadmap, rule) do
    {deferred, rows} =
      roadmap.changes |> Enum.sort_by(& &1.id) |> Enum.split_with(&(&1.state == :deferred))

    open = length(rows)
    waiting = for row <- rows, row.unmet_dependencies != [] and row.free == [], do: row.id
    dependents = dependents(rows)
    edges = for row <- rows, dep <- row.unmet_dependencies, do: {row, dep}

    %{
      rule: Atom.to_string(rule),
      open: open,
      by_status: Enum.frequencies_by(rows, &(&1.status || "none")),
      waiting: length(waiting),
      waiting_share: share(length(waiting), open),
      waiting_changes: waiting,
      runnable: for(row <- rows, row.status == "approved", row.free != [], do: row.id),
      unmet_edges: length(edges),
      holding_edges:
        Enum.count(edges, fn {row, dep} -> Enum.any?(row.held, &(dep in elem(&1, 1))) end),
      held_tasks: rows |> Enum.map(&map_size(&1.held)) |> Enum.sum(),
      dependent_tasks:
        for(row <- rows, row.unmet_dependencies != [], do: map_size(row.held) + length(row.free))
        |> Enum.sum(),
      depths:
        rows
        |> Enum.filter(& &1.wave)
        |> Enum.frequencies_by(&Integer.to_string(&1.wave + 1)),
      in_a_cycle: Enum.count(rows, &(&1.wave == nil)),
      longest_chain: longest(rows),
      finished: for(row <- rows, finished?(row), do: row.id),
      most_waited_on: most_waited_on(rows, dependents),
      deferred_changes: Enum.map(deferred, & &1.id),
      deferred_tasks: rows |> Enum.map(& &1.tasks.deferred) |> Enum.sum()
    }
  end

  defp finished?(%{tasks: %{ticked: ticked, total: total, deferred: deferred}}),
    do: total + deferred > 0 and ticked == total

  defp share(_part, 0), do: 0
  defp share(part, whole), do: round(part * 100 / whole)

  defp longest(rows) do
    by_id = Map.new(rows, &{&1.id, &1})

    case rows |> Enum.filter(& &1.wave) |> Enum.sort_by(&{-&1.wave, &1.id}) do
      [] ->
        %{length: 0, from: nil, to: nil, changes: []}

      [deepest | _] ->
        chain = walk(deepest, by_id)
        %{length: length(chain), from: hd(chain), to: List.last(chain), changes: chain}
    end
  end

  defp walk(%{wave: 0} = row, _by_id), do: [row.id]

  defp walk(row, by_id) do
    next =
      row.unmet_dependencies
      |> Enum.map(&by_id[&1])
      |> Enum.filter(&(&1 && &1.wave == row.wave - 1))
      |> Enum.min_by(& &1.id, fn -> nil end)

    [row.id | if(next, do: walk(next, by_id), else: [])]
  end

  defp dependents(rows) do
    for row <- rows, dep <- row.unmet_dependencies, reduce: %{} do
      acc -> Map.update(acc, dep, [row.id], &[row.id | &1])
    end
  end

  defp most_waited_on(rows, dependents) do
    rows
    |> Enum.map(fn row ->
      %{
        id: row.id,
        waiting: row.id |> closure(dependents) |> length(),
        direct: dependents |> Map.get(row.id, []) |> length(),
        ticked: row.tasks.ticked,
        tasks: row.tasks.total
      }
    end)
    |> Enum.filter(&(&1.waiting > 0))
    |> Enum.sort_by(&{-&1.waiting, -&1.direct, &1.id})
    |> Enum.take(5)
  end

  @doc "The changes that reach `id` through unmet dependencies, `id` itself left out."
  @spec closure(String.t(), %{String.t() => [String.t()]}) :: [String.t()]
  def closure(id, dependents),
    do: id |> reach(dependents, MapSet.new()) |> MapSet.delete(id) |> MapSet.to_list()

  defp reach(id, dependents, seen) do
    if MapSet.member?(seen, id),
      do: seen,
      else:
        Enum.reduce(Map.get(dependents, id, []), MapSet.put(seen, id), &reach(&1, dependents, &2))
  end

  @doc "`figures` as text."
  @spec render(t()) :: String.t()
  def render(f) do
    statuses = f.by_status |> Enum.sort() |> Enum.map_join(", ", fn {s, n} -> "#{s} #{n}" end)

    depths =
      f.depths
      |> Enum.sort_by(&String.to_integer(elem(&1, 0)))
      |> Enum.map_join(" ", fn {d, n} -> "#{d}:#{n}" end)

    chain =
      case f.longest_chain do
        %{length: 0} -> "none"
        c -> "#{c.length} links, from #{c.from} to #{c.to}"
      end

    top =
      Enum.map_join(f.most_waited_on, "", fn r ->
        "  #{r.id}  #{r.waiting} waiting, #{r.direct} direct, #{r.ticked} of #{r.tasks} tasks ticked\n"
      end)

    """
    rule: #{f.rule}
    open changes: #{f.open} (#{statuses})
    waiting on an unmet dependency: #{f.waiting} of #{f.open} (#{f.waiting_share}%)
    approved changes with a free task: #{length(f.runnable)}
    unmet edges: #{f.unmet_edges}, #{f.holding_edges} holding a task; tasks held: #{f.held_tasks} of #{f.dependent_tasks}
    depths: #{depths}#{if f.in_a_cycle > 0, do: " (#{f.in_a_cycle} in a cycle)", else: ""}
    longest chain: #{chain}
    every task ticked, not archived: #{length(f.finished)}#{if f.finished != [], do: " (" <> Enum.join(f.finished, ", ") <> ")", else: ""}
    deferred: #{length(f.deferred_changes)} changes#{if f.deferred_changes != [], do: " (" <> Enum.join(f.deferred_changes, ", ") <> ")", else: ""}, #{f.deferred_tasks} tasks
    most waited on:
    #{top}\
    """
  end
end
