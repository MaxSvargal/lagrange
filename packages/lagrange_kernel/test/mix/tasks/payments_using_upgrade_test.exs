defmodule Mix.Tasks.PaymentsUsingUpgradeTest do
  @moduledoc """
  The kernel upgrader names each product call of the removed
  `LagrangePayments.Provider.using/3,4` (`platform/FR-362`).
  """
  use ExUnit.Case, async: true

  @tag subject: "Mix.Tasks.LagrangeKernel.Upgrade/covers-payments-using"
  test "one step names the calls of using/3 and using/4 and covers both rows" do
    assert [{_commit, step, covers: covers}] =
             for(
               {"55e301e1", _step, _covers} = entry <-
                 Mix.Tasks.LagrangeKernel.Upgrade.steps(nil, "old", "new"),
               do: entry
             )

    assert is_function(step, 1)

    assert Enum.sort(covers) == [
             "fun LagrangePayments.Provider.using/3",
             "fun LagrangePayments.Provider.using/4"
           ]
  end
end
