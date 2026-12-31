defmodule LagrangeTestKit.PropertyTierTest do
  @moduledoc "`testing/FR-1474`, `testing/FR-1475`: the run count and deadline of a database property."
  # protects: a database property runs few cases in precommit and many at
  # night, and a loaded host stretches its deadline
  # sync: the host reading is one per node
  use ExUnit.Case, async: false

  alias LagrangeTestKit.{Env, Load, Property}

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

  @tag scenario: "testing/FR-1475/S1"
  test "a host at half the reference speed gives the same work twice the time" do
    previous = Load.keep(%{factor: 1.0, load: 1.0, cpus: 16})
    on_exit(fn -> Load.keep(previous) end)
    reference = Property.deadline(30, 200)

    Load.keep(%{factor: 2.0, load: 32.0, cpus: 16})

    assert Property.deadline(30, 200) == 2 * reference
    assert Property.deadline(60, 200) > Property.deadline(30, 200)
    assert Property.deadline(0, 1) == 120_000
  end
end
