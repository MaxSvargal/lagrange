defmodule Lagrange.Loop.Turn.Escalate do
  @moduledoc """
  The turn one tier up after two failed checks on a task's tier, in a session
  of its own on the next tier's entry (`coding-loop/FR-2157`, `coding-loop/FR-2181`).
  """
  @moduledoc tier: :internal
  use Lagrange.Loop.Turn

  @impl true
  def name, do: :escalate

  @impl true
  def prompt(_task, %{ctx: ctx, failure: failure}), do: Lagrange.Loop.Prompt.restart(ctx, failure)

  @impl true
  def next(:findings, _ctx), do: :escalate
  def next(_outcome, _ctx), do: :tick
end
