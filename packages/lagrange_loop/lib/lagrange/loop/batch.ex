defmodule Lagrange.Loop.Batch do
  @moduledoc """
  Whether the next task joins the session's batch (`coding-loop/FR-051`)
  and whether the session rotates at a task boundary (`coding-loop/FR-052`).
  The budget bounds a batch, and `batch_tasks` when set; the overlap and
  affinity tests (`coding-loop/FR-347`) only order the tasks that may run
  next (`rank/2`, `Lagrange.Loop.Schedule`). `plan/2` forms the sessions
  the runner forms when each task's size is its estimate.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Schedule

  @task_tokens 80_000
  @prefix_tokens 40_000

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
  `batch_tasks` when it is set, another model entry or another line. The
  budget test is `over_budget/3`.
  """
  @spec refusal(t(), map(), String.t(), term(), pos_integer() | nil) :: String.t() | nil
  def refusal(batch, _task, model, line, cap) do
    cond do
      is_integer(cap) and length(batch.tasks) >= cap -> "the batch holds batch_tasks: #{cap}"
      model != batch.model -> "the task runs on #{model}, the batch on #{batch.model}"
      line != batch.line -> "the task's change runs in another line"
      true -> nil
    end
  end

  @doc """
  The order key of `task` against `batch`, the larger first: a task whose
  write set overlaps the batch's or names only the batch's apps, then the
  highest affinity (`coding-loop/FR-051`, `coding-loop/FR-347`).
  """
  @spec rank(t(), map()) :: {boolean(), float()}
  def rank(batch, task), do: {overlaps?(batch, task), affinity(batch, task)}

  @doc """
  A task's estimate (`coding-loop/FR-052`): its `{tokens: N}`, else the
  mean size of the session's closed tasks (`sizes`), else the mean of the
  product's recent closed tasks (`history`), else #{@task_tokens}.
  """
  @spec estimate(map(), [non_neg_integer()], [non_neg_integer()]) :: pos_integer()
  def estimate(task, sizes, history),
    do: task[:estimate] || mean(sizes) || mean(history) || @task_tokens

  defp mean([]), do: nil
  defp mean(sizes), do: max(div(Enum.sum(sizes), length(sizes)), 1)

  @doc """
  The sessions the runner forms from `tasks` (open, in run order) when
  each task's size is its estimate, as `%{model, tasks, peak}`. A session
  starts at `:prefix` tokens (its first call's context, default #{@prefix_tokens}) and takes the next
  task `Lagrange.Loop.Schedule.next/4` picks while `refusal/5` and
  `over_budget/3` admit it. Options: `:model_of` (task to model), `:rule`,
  `:cap`, `:budget`, `:prefix` and `:estimate` (task to
  tokens, default `estimate(task, [], [])`).
  """
  @spec plan([map()], keyword()) :: [%{model: String.t(), tasks: [map()], peak: integer()}]
  def plan(tasks, opts) do
    estimate = opts[:estimate] || (&estimate(&1, [], []))
    fold(tasks, nil, [], Map.new(opts) |> Map.put(:estimate, estimate))
  end

  defp fold([], open, acc, _o),
    do: (List.wrap(open) ++ acc) |> Enum.reverse() |> Enum.map(&Map.delete(&1, :batch))

  defp fold(tasks, open, acc, o) do
    batch = open && open.batch
    fits? = &(open && is_nil(refusal(batch, &1, o.model_of.(&1), :line, o[:cap])))
    {task, rest, _ahead} = Schedule.next(tasks, batch, o.rule, fits?)

    {open, acc} =
      if fits?.(task) && is_nil(over_budget(open.peak, o.estimate.(task), o.budget)) do
        {%{
           open
           | batch: add(batch, task),
             tasks: open.tasks ++ [task],
             peak: open.peak + o.estimate.(task)
         }, acc}
      else
        acc = if open, do: [open | acc], else: acc
        model = o.model_of.(task)
        peak = Map.get(o, :prefix, @prefix_tokens) + o.estimate.(task)
        {%{batch: new(task, model, :line), model: model, tasks: [task], peak: peak}, acc}
      end

    fold(rest, open, acc, o)
  end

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
