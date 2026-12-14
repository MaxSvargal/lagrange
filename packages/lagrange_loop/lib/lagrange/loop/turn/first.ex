defmodule Lagrange.Loop.Turn.First do
  @moduledoc "The first turn of a task in a new session (`coding-loop/FR-004`)."
  @moduledoc tier: :internal
  use Lagrange.Loop.Turn

  @impl true
  def name, do: :first

  @impl true
  def prompt(_task, %{ctx: ctx}), do: Lagrange.Loop.Prompt.first(ctx)
end
