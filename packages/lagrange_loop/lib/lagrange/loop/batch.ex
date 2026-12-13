defmodule Lagrange.Loop.Batch do
  @moduledoc """
  Whether the next task joins the session's batch (`coding-loop/FR-051`)
  and whether the session rotates at a task boundary (`coding-loop/FR-052`).
  Under `batch_rule: :overlap` a task joins when its write set overlaps the
  batch's, and the runner takes tasks in `tasks.md` order. Under
  `batch_rule: :affinity`, the default, a task also joins when its
  affinity to one task of the batch reaches `batch_affinity`
  (`coding-loop/FR-347`), and the runner may take a later task of the
  change first when no dependency holds it back (`coding-loop/FR-348`,
  `Lagrange.Loop.Schedule`).
  """
  @moduledoc tier: :internal

  @type t :: %{
          tasks: [String.t()],
          paths: MapSet.t(),
          apps: MapSet.t(),
          keys: [MapSet.t()],
          model: String.t() | nil,
          line: term()
        }

  @doc "A batch holding only `task`."
  @spec new(map(), String.t(), term()) :: t()
  def new(task, model, line),
    do: %{
      tasks: [task.id],
      paths: MapSet.new(task.paths),
      apps: MapSet.new(task.apps),
      keys: [keys(task)],
      model: model,
      line: line
    }

  @doc "The batch with `task` added."
  @spec add(t(), map()) :: t()
  def add(batch, task),
    do: %{
      batch
      | tasks: batch.tasks ++ [task.id],
        paths: MapSet.union(batch.paths, MapSet.new(task.paths)),
        apps: MapSet.union(batch.apps, MapSet.new(task.apps)),
        keys: batch.keys ++ [keys(task)]
    }

  @doc """
  Why `task` cannot join `batch`, or `nil` when it joins: the cap
  `batch_tasks`, another model entry, another line, or the join test of
  `rule`. Under `:overlap` the task's write set must overlap the batch's or
  name only the batch's apps; under `:affinity` it may instead reach an
  affinity of `threshold` (`coding-loop/FR-347`).
  """
  @spec refusal(t(), map(), String.t(), term(), pos_integer(), :overlap | :affinity, number()) ::
          String.t() | nil
  def refusal(batch, task, model, line, cap, rule, threshold) do
    cond do
      length(batch.tasks) >= cap -> "the batch holds batch_tasks: #{cap}"
      model != batch.model -> "the task runs on #{model}, the batch on #{batch.model}"
      line != batch.line -> "the task's change runs in another line"
      overlaps?(batch, task) -> nil
      rule == :overlap -> "the task's write set does not overlap the batch's"
      true -> below(affinity(batch, task), threshold)
    end
  end

  defp below(affinity, threshold) when affinity >= threshold, do: nil

  defp below(affinity, threshold),
    do:
      "the task's write set does not overlap the batch's and its affinity " <>
        "#{Float.round(affinity, 2)} is below batch_affinity #{threshold}"

  defp overlaps?(batch, task) do
    empty? = task.paths == [] and task.apps == []
    apps = MapSet.new(task.apps)

    empty? or not MapSet.disjoint?(batch.paths, MapSet.new(task.paths)) or
      (task.apps != [] and MapSet.subset?(apps, batch.apps))
  end

  @doc """
  The keys of `task`'s write set (`coding-loop/FR-347`): `{:app, name}` for
  each app it names and each app (`packages/NAME/` or `apps/NAME/`) its
  paths lie under, and `{:dir, path}` for each directory between that
  app's root and each path, by its path from the repository root. A path
  outside any app adds each of its directories except the root; a path
  ending in `/` is a directory and counts itself.
  """
  @spec keys(map()) :: MapSet.t()
  def keys(task) do
    apps = Enum.map(task.apps, &{:app, &1})
    MapSet.new(apps ++ Enum.flat_map(task.paths, &path_keys/1))
  end

  defp path_keys(path) do
    parts = String.split(path, "/", trim: true)
    dirs = if String.ends_with?(path, "/"), do: parts, else: Enum.drop(parts, -1)

    case dirs do
      [top, name | rest] when top in ["packages", "apps"] ->
        [{:app, name} | prefixes([top, name], rest)]

      _ ->
        prefixes([], dirs)
    end
  end

  defp prefixes(root, rest),
    do: for(i <- 1..length(rest)//1, do: {:dir, Enum.join(root ++ Enum.take(rest, i), "/")})

  @doc """
  The affinity of `task` to `batch`: the largest Jaccard index between
  the task's keys and the keys of one task in the batch, 0 when either
  key set is empty (`coding-loop/FR-347`).
  """
  @spec affinity(t(), map()) :: float()
  def affinity(batch, task) do
    mine = keys(task)
    batch.keys |> Enum.map(&jaccard(mine, &1)) |> Enum.max(fn -> 0.0 end)
  end

  @doc "The Jaccard index of two sets, 0 when either is empty."
  @spec jaccard(MapSet.t(), MapSet.t()) :: float()
  def jaccard(a, b) do
    if MapSet.size(a) == 0 or MapSet.size(b) == 0,
      do: 0.0,
      else: MapSet.size(MapSet.intersection(a, b)) / MapSet.size(MapSet.union(a, b))
  end

  @doc """
  A closed task's size (`coding-loop/FR-052`): the session's `peak` less
  its context when the task started, the peak before the task or, for the
  session's first task, the context of its first call (`start`), so the
  session's fixed prefix is not counted as the task's.
  """
  @spec size(non_neg_integer(), non_neg_integer(), non_neg_integer() | nil) :: non_neg_integer()
  def size(peak, start_peak, start), do: max(peak - max(start_peak, start || 0), 0)

  @doc """
  Why the session rotates before a task estimated at `estimate`, or `nil`:
  its peak context plus the estimate exceeds `budget`.
  """
  @spec over_budget(non_neg_integer(), non_neg_integer() | nil, pos_integer()) :: String.t() | nil
  def over_budget(_peak, nil, _budget), do: nil

  def over_budget(peak, estimate, budget) do
    if peak + estimate > budget,
      do: "peak #{peak} plus the estimate #{estimate} exceeds session_tokens #{budget}"
  end
end
