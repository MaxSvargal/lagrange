defmodule Lagrange.Loop.Turn.Repair do
  @moduledoc "The repair turn after a failed check, in the coder's own session (`coding-loop/FR-004`)."
  @moduledoc tier: :internal
  use Lagrange.Loop.Turn

  @impl true
  def name, do: :repair

  @impl true
  def prompt(_task, %{fields: fields, findings: findings, last: last}),
    do: Lagrange.Loop.Prompt.repair(fields, findings, last)

  @impl true
  def next(:findings, _ctx), do: :escalate
  def next(_outcome, _ctx), do: :tick
end
