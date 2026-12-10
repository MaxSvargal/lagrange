defmodule Lagrange.Loop.Turn.Rewrite do
  @moduledoc """
  The turn a `rewrite: REASON` answer starts: a fresh session that rewrites an
  overflowed task from its notes (`coding-loop/FR-606`).
  """
  @moduledoc tier: :internal
  use Lagrange.Loop.Turn

  @impl true
  def name, do: :rewrite

  @impl true
  def prompt(_task, %{ctx: ctx, notes: notes, reason: reason}),
    do: Lagrange.Loop.Prompt.rewrite(ctx, notes, reason)
end
