defmodule Lagrange.Loop.Turn.Next do
  @moduledoc "The turn of a task that resumes the session of the task before it (`coding-loop/FR-051`)."
  @moduledoc tier: :internal
  use Lagrange.Loop.Turn

  @impl true
  def name, do: :next

  @impl true
  def prompt(_task, %{ctx: ctx}), do: Lagrange.Loop.Prompt.next(ctx)
end
