# protects: coding-loop/FR-1972 no gate of Lagrange starts a real agent turn: the
# precommit and prepush lists hold no rehearsal step, so a gate needs no signed-in
# agent account and no model quota.
defmodule Ops.Gates.NoAgentTurnTest do
  use ExUnit.Case, async: true

  @tag scenario: "coding-loop/FR-1972/S1"
  test "the precommit and prepush lists hold no rehearsal step" do
    for gate <- [:precommit, :prepush] do
      names = Enum.map(Ops.Gates.steps(gate), & &1.name)
      refute Enum.any?(names, &String.contains?(&1, "rehearsal")), "#{gate}: #{inspect(names)}"
    end
  end
end
