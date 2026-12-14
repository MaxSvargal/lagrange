defmodule Lagrange.Loop.Turn.Continue do
  @moduledoc "The turn that continues an overflowed task in a fresh session (`coding-loop/FR-377`)."
  @moduledoc tier: :internal
  use Lagrange.Loop.Turn

  @impl true
  def name, do: :continue

  @impl true
  def prompt(_task, %{ctx: ctx, note: note}), do: Lagrange.Loop.Prompt.continue(ctx, note)
end
