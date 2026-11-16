# protects: gates/FR-006 - Lagrange's precommit and prepush each list the
# sobelow step once.
defmodule Ops.Gates.SobelowListsTest do
  use ExUnit.Case, async: true

  @tag subject: "gates/FR-006/S6"
  test "gates/FR-006/S6 Lagrange lists the step in both gates" do
    for gate <- [:precommit, :prepush] do
      names = Enum.map(Ops.Gates.list(gate), & &1.name)
      assert Enum.count(names, &(&1 == "sobelow")) == 1, "#{gate}: #{inspect(names)}"
    end
  end
end
