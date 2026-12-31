defmodule LagrangeTestKit.PropertyTierTest do
  @moduledoc "`testing/FR-1474`: the run count of a database property."
  # protects: a database property runs few cases in precommit and many at
  # night
  use ExUnit.Case, async: true

  alias LagrangeTestKit.{Env, Property}

  defp runs(gate) do
    Env.with_env(%{"LAGRANGE_GATE" => gate})
    Property.runs()
  end

  @tag scenario: "testing/FR-1474/S1"
  test "precommit runs fewer cases than prepush, and nightly more" do
    assert runs("precommit") < runs("prepush")
    assert runs("prepush") < runs("nightly")
    assert runs(nil) == runs("prepush")
  end

  test "a gate no tier names is refused" do
    assert_raise ArgumentError, ~r/LAGRANGE_GATE=weekly/, fn -> runs("weekly") end
  end

  test "a pinned count holds under every gate and states a reason" do
    Env.with_env(%{"LAGRANGE_GATE" => "precommit"})
    assert Property.runs(500, "each case is one insert") == 500
    assert_raise FunctionClauseError, fn -> Property.runs(500, "") end
  end
end
