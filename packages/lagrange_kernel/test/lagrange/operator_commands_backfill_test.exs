defmodule Lagrange.OperatorCommandsBackfillTest do
  @moduledoc "The studio account backfill is a declared operator command (`platform/FR-323`)."
  use ExUnit.Case, async: true

  @tag subject: "platform/FR-323/S1"
  test "mix lagrange.op lists operators.backfill_studio_accounts" do
    LagrangeTestKit.Shell.capture()

    assert catch_exit(Mix.Tasks.Lagrange.Op.run(["nope"])) == {:shutdown, 1}
    assert_received {:mix_shell, :error, [listing]}

    assert listing =~
             "operators.backfill_studio_accounts -- gives each operator without a studio account one in the house tenant"

    assert {:ok, {Lagrange.Operators.Commands, :backfill_studio_accounts}} =
             Lagrange.Platform.Release.operator("operators.backfill_studio_accounts")
  end
end
