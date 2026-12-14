defmodule Lagrange.Loop.Turn.Blocked do
  @moduledoc """
  The turn that hands a blocked note that is not one back to its session with
  the rule it broke (`coding-loop/FR-780`, `coding-loop/FR-808`).
  """
  @moduledoc tier: :internal
  use Lagrange.Loop.Turn

  @impl true
  def name, do: :blocked

  @impl true
  def prompt(_task, %{fields: fields, rule: rule}), do: Lagrange.Loop.Prompt.blocked(fields, rule)
end
