# Promoted from openspec/changes/operator-lifecycle-commands-take-effect/contract/studio_account_keeps_its_house_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Axonn.Promoted.OperatorLifecycleCommandsTakeEffect.StudioAccountKeepsItsHouseTest do
  @moduledoc """
  `operators/FR-016/S1` -- a handoff for an operator whose studio account was
  removed from the house tenant puts the membership back.
  `operators/FR-016/S2` -- the backfill puts it back too, and says how many it
  put back.

  The removal is the organization settings' own: `withdraw_membership`, as a
  member of the house tenant makes it.
  """
  # Sync: every operator shares the one house tenant.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Accounts
  alias Axonn.Operators
  alias Axonn.Operators.Commands

  defp operator do
    email = "keeps-house-#{System.unique_integer([:positive])}@example.test"
    {:ok, operator} = Operators.create_operator(email, authorize?: false)
    operator
  end

  defp account(operator) do
    {:ok, account} = Accounts.operator_account(operator.id, authorize?: false)
    account
  end

  defp member?(operator) do
    case Accounts.membership_for(account(operator).id, operator.house_tenant_id,
           authorize?: false,
           not_found_error?: false
         ) do
      {:ok, %{}} -> true
      {:ok, nil} -> false
    end
  end

  defp remove_from_house(operator) do
    {:ok, membership} =
      Accounts.membership_for(account(operator).id, operator.house_tenant_id, authorize?: false)

    :ok = Accounts.withdraw_membership(membership, authorize?: false)
    refute member?(operator)
  end

  describe "operators/FR-016/S1" do
    @describetag scenario: "operators/FR-016/S1"

    test "a handoff after the removal restores the membership" do
      operator = operator()
      assert member?(operator)

      remove_from_house(operator)

      assert {:ok, url} = Operators.studio_handoff(operator, Ash.UUID.generate())
      assert url =~ "/operator-handoff/"

      assert member?(operator), "the studio account is still outside the house tenant"
    end

    @tag subject: "Axonn.Operators/operator-that-never-lost-membership"
    test "an operator that never lost the membership is unchanged" do
      operator = operator()
      %{id: before_id} = account(operator)

      assert {:ok, %{id: ^before_id}} = Operators.studio_account(operator)
      assert member?(operator)
    end
  end

  describe "operators/FR-016/S2" do
    @describetag scenario: "operators/FR-016/S2"

    test "the backfill restores the membership and says how many" do
      operator = operator()
      remove_from_house(operator)

      assert {:ok, line} = Commands.backfill_studio_accounts()
      assert member?(operator)
      assert line =~ ~r/restored the house membership of \d+/

      assert {:ok, again} = Commands.backfill_studio_accounts()
      refute again =~ "restored"
    end
  end
end
