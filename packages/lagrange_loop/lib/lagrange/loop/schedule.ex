defmodule Lagrange.Loop.Schedule do
  @moduledoc """
  The order the runner takes a change's open tasks in under `batch_rule:
  :affinity` (`coding-loop/FR-348`): greedy list scheduling over each
  change's dependency graph. A task depends on every earlier task its
  `{after: ...}` marker or its text names by number, every earlier task it
  shares a path with, and every earlier task when either of the two has an
  empty write set. At a task boundary the ready tasks are those whose
  dependencies have all run; the pick is the ready task of the first
  change that joins the open batch with the highest affinity
  (`coding-loop/FR-347`), the earlier on a tie, and the first task when
  none joins or no batch is open. Under `:overlap` the pick is always the
  first task.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Batch

  @number ~r/(?<![\w.])\d+\.\d+(?![\w.]*\w)/

  @doc """
  The next task of `tasks` (open, in run order) for `batch` (the open
  batch or `nil`) under `rule`, as `{task, rest, ahead}`: `rest` the tasks
  still open, `ahead` the ids of the earlier open tasks of its change it
  runs before. `joins?` tells whether a task passes the batch's join test.
  """
  @spec next([map(), ...], Batch.t() | nil, :overlap | :affinity, (map() -> boolean())) ::
          {map(), [map()], [String.t()]}
  def next([first | rest], batch, rule, _joins?) when is_nil(batch) or rule == :overlap,
    do: {first, rest, []}

  def next([first | _] = tasks, batch, :affinity, joins?) do
    change = Enum.filter(tasks, &(&1.change == first.change))

    pick =
      change
      |> ready()
      |> Enum.filter(joins?)
      |> Enum.with_index()
      |> Enum.max_by(fn {t, i} -> {Batch.affinity(batch, t), -i} end, fn -> {first, 0} end)
      |> elem(0)

    ahead = change |> Enum.take_while(&(&1 != pick)) |> Enum.map(& &1.id)
    {pick, List.delete(tasks, pick), ahead}
  end

  @doc "The tasks of one change's open `tasks` whose dependencies among them have all run."
  @spec ready([map()]) :: [map()]
  def ready(tasks) do
    tasks
    |> Enum.with_index()
    |> Enum.filter(fn {t, i} -> not Enum.any?(Enum.take(tasks, i), &depends?(t, &1)) end)
    |> Enum.map(&elem(&1, 0))
  end

  @doc "Whether `later` depends on `earlier`, a task before it in `tasks.md` order."
  @spec depends?(map(), map()) :: boolean()
  def depends?(later, earlier) do
    empty?(later) or empty?(earlier) or earlier.id in named(later) or
      not MapSet.disjoint?(MapSet.new(later.paths), MapSet.new(earlier.paths))
  end

  defp empty?(task), do: task.paths == [] and task.apps == []

  defp named(task) do
    after_ids =
      task
      |> Map.get(:markers, %{})
      |> Map.get("after", "")
      |> String.split(~r/[\s,]+/, trim: true)

    after_ids ++ (Regex.scan(@number, task.text) |> List.flatten())
  end
end
