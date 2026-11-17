defmodule Ops.OpenspecCheckBudgetTest do
  @moduledoc "`mix openspec.check` gives each step 5 s and the run 30 s, and starts every check at once (`gates/FR-028`)."
  use ExUnit.Case, async: true

  @tag scenario: "gates/FR-028/S1"
  test "gates/FR-028/S1 every step carries the budget" do
    steps = Ops.Gates.steps(:openspec_check)

    assert for(step <- steps, step.budget_s != 5, do: step.name) == []
    assert Ops.Gates.run_budget_s(:openspec_check) == 30

    checks = Enum.filter(steps, & &1.check)
    assert length(checks) > 20
    assert for(step <- checks, step.after != [], do: step.name) == []
  end
end
