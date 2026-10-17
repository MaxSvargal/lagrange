# Promoted from openspec/changes/operator-lifecycle-commands-take-effect/contract/operator_standing_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Axonn.Promoted.OperatorLifecycleCommandsTakeEffect.OperatorStandingTest do
  @moduledoc """
  `operators/FR-017/S3` -- an operator struct loaded before the disable
  passes no policy afterwards.

  A page opened before the disable holds the struct it loaded, whatever the
  disable did to the row and the tokens, so the check reads the row.
  """
  # Sync: every operator shares the one house tenant.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Operators.AuditEvent

  defp operator do
    email = "standing-#{System.unique_integer([:positive])}@example.test"
    {:ok, operator} = Axonn.Operators.create_operator(email, authorize?: false)
    {:ok, loaded} = Axonn.Operators.get_operator_by_email(email, authorize?: false)
    assert loaded.id == operator.id
    loaded
  end

  describe "operators/FR-017/S3" do
    @describetag scenario: "operators/FR-017/S3"

    test "a struct loaded before the disable is refused after it" do
      stale = operator()

      assert Ash.can?({AuditEvent, :read}, stale), "an enabled operator reads the log"

      {:ok, _disabled} = Axonn.Operators.disable_operator(stale, authorize?: false)

      refute Ash.can?({AuditEvent, :read}, stale),
             "a disabled operator's earlier struct still passes the operator policy"
    end

    @tag subject: "Axonn.Operators.AuditEvent/struct-that-names-no-row"
    test "a struct that names no row is refused" do
      forged = %{operator() | id: Ash.UUID.generate()}

      refute Ash.can?({AuditEvent, :read}, forged)
    end
  end
end
