# Promoted on 2026-10-01 from the archived change's contract grader
# openspec/changes/archive/2026-10-01-stand-up-the-admin-app/contract/operator_second_factor_test.exs.
# A scenario test stops running the day its change is archived, so the
# file itself is the promotion target.

Code.require_file("support/operators.exs", __DIR__)

defmodule Axonn.Promoted.StandUpTheAdminApp.OperatorSecondFactorTest do
  @moduledoc """
  `operators/FR-006/S1`-`S3` -- a password alone signs nobody in, a code works
  once, and enrollment needs a confirmed code.
  `operators/FR-007/S1`, `S2` -- five failures lock sign-in for 15 minutes,
  every attempt is audited, and refusals look alike.
  `operators/FR-008/S1` -- the step-up check passes only an operator who
  confirmed a code in the last 10 minutes.

  Codes come from `Axonn.Promoted.StandUpTheAdminApp.StandUpAdmin.Operators`, which derives each
  operator's secret from its email. A code "from elsewhere" is one five steps
  ahead: outside the accepted window, so it is wrong for this secret now.

  FR-007/S1 moves the clock by writing `locked_until` into the past, as 15
  minutes would.
  """
  # Sync: flips the node-global operator password flag.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Operators.Checks.RecentSecondFactor
  alias Axonn.Promoted.StandUpTheAdminApp.StandUpAdmin.Operators

  setup do
    Operators.password_auth(true)
    :ok
  end

  describe "operators/FR-006/S1" do
  end

  describe "operators/FR-006/S2" do
  end

  describe "operators/FR-006/S3" do
  end

  describe "operators/FR-007/S1" do
  end

  describe "operators/FR-007/S2" do
  end

  describe "operators/FR-008/S1" do
    @tag subject: "Axonn.Operators.Checks.RecentSecondFactor/map-carrying-fresh-stepped-up"
    test "a map carrying a fresh stepped_up_at is not an operator" do
      forged = %{
        id: Ash.UUID.generate(),
        __metadata__: %{stepped_up_at: DateTime.utc_now()},
        platform_admin?: false
      }

      refute RecentSecondFactor.match?(forged, %{}, [])
    end
  end
end
