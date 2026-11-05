defmodule Lagrange.Loop.Batch do
  @moduledoc """
  Whether the next task joins the session's batch (`coding-loop/FR-051`)
  and whether the session rotates at a task boundary (`coding-loop/FR-052`).
  The runner never reorders tasks to grow a batch.
  """
  @moduledoc tier: :internal

  @type t :: %{
          tasks: [String.t()],
          paths: MapSet.t(),
          apps: MapSet.t(),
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
        apps: MapSet.union(batch.apps, MapSet.new(task.apps))
    }

  @doc """
  Why `task` cannot join `batch`, or `nil` when it joins: its write set
  neither overlaps the batch's nor names only the batch's apps, another
  model entry, another line, or the cap `batch_tasks`.
  """
  @spec refusal(t(), map(), String.t(), term(), pos_integer()) :: String.t() | nil
  def refusal(batch, task, model, line, cap) do
    cond do
      length(batch.tasks) >= cap -> "the batch holds batch_tasks: #{cap}"
      model != batch.model -> "the task runs on #{model}, the batch on #{batch.model}"
      line != batch.line -> "the task's change runs in another line"
      not overlaps?(batch, task) -> "the task's write set does not overlap the batch's"
      true -> nil
    end
  end

  defp overlaps?(batch, task) do
    empty? = task.paths == [] and task.apps == []
    apps = MapSet.new(task.apps)

    empty? or not MapSet.disjoint?(batch.paths, MapSet.new(task.paths)) or
      (task.apps != [] and MapSet.subset?(apps, batch.apps))
  end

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
