defmodule Gatehouse.BudgetEnvTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Budget

  @quiet "+sbwt none +sbwtdcpu none +sbwtdio none"

  @tag scenario: "testing/FR-908/S1"
  test "child VMs get busy-wait off and the budget's compile partitions, an operator's value kept" do
    assert Budget.child_env(%{"ERL_AFLAGS" => "+pc unicode"}, 3, setting: :off) == [
             {"ERL_AFLAGS", "+pc unicode " <> @quiet},
             {"MIX_OS_DEPS_COMPILE_PARTITION_COUNT", "3"}
           ]

    current = %{
      "ERL_AFLAGS" => "+pc unicode " <> @quiet,
      "MIX_OS_DEPS_COMPILE_PARTITION_COUNT" => "1"
    }

    assert Budget.child_env(current, 5, setting: :off) == []
    assert Budget.child_env(%{}, nil, setting: :off) == [{"ERL_AFLAGS", @quiet}]
  end
end
