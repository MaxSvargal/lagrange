defmodule Ops.Gates.WarnClassTest do
  # protects: verification/FR-9192 a check of the register's warn class reports and never refuses
  use ExUnit.Case, async: true

  @warn_class ~w(complexity prompt_names layers package_surface deprecations rule_tests docs.rules consumers time_budget)

  @tag scenario: "verification/FR-9192/S1"
  test "each warn-class step of precommit and prepush is a standing report" do
    found =
      for gate <- [:precommit, :prepush],
          step <- Ops.Gates.steps(gate),
          step.name in @warn_class,
          uniq: true,
          do: {step.name, step.warns}

    assert found != []
    assert Enum.all?(found, &match?({_, :report}, &1)), inspect(found)
  end
end
