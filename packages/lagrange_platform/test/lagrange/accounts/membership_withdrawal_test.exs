defmodule Lagrange.Accounts.MembershipWithdrawalTest do
  @moduledoc """
  Task 2.3 — `accounts/FR-002/S2`: a member of a different organization is
  refused, and the grant remains.

  The refusal is the half that a passing feature does not demonstrate. Before
  this change `withdraw` had no policy at all and Ash refused it for everyone
  but the platform operator; the policy added here admits somebody, and this
  file is what says who it did not admit.
  """
  use Lagrange.Platform.DataCase, async: true

  require Ash.Query

  alias Lagrange.Accounts.Membership
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    tenant_id = Ash.UUID.generate()
    elsewhere = Ash.UUID.generate()

    {alice, _} = Generators.Accounts.user()
    {bob, _} = Generators.Accounts.user()
    {mallory, _} = Generators.Accounts.user()
    {stranger, _} = Generators.Accounts.user()

    Generators.Accounts.membership(alice, tenant_id)
    bob_grant = Generators.Accounts.membership(bob, tenant_id)
    Generators.Accounts.membership(mallory, elsewhere)

    %{
      tenant_id: tenant_id,
      alice: alice,
      bob: bob,
      mallory: mallory,
      stranger: stranger,
      bob_grant: bob_grant
    }
  end

  @tag criterion: "accounts/FR-002/S2"
  @tag subject: "Lagrange.Accounts.Membership/member-different-organization-refused-grant"
  test "a member of a different organization is refused and the grant remains", ctx do
    assert {:error, %Ash.Error.Forbidden{}} = withdraw(ctx.bob_grant, ctx.mallory)
    assert still_granted?(ctx.bob_grant)
  end

  @tag criterion: "accounts/FR-002/S2"
  @tag subject: "Lagrange.Accounts.Membership/someone-member-nothing-refused"
  test "someone who is a member of nothing is refused", ctx do
    assert {:error, %Ash.Error.Forbidden{}} = withdraw(ctx.bob_grant, ctx.stranger)
    assert still_granted?(ctx.bob_grant)
  end

  @tag subject: "Lagrange.Accounts.Membership/actorless-withdrawal-refused"
  test "an actorless withdrawal is refused", ctx do
    assert {:error, %Ash.Error.Forbidden{}} = withdraw(ctx.bob_grant, nil)
    assert still_granted?(ctx.bob_grant)
  end

  @tag subject: "Lagrange.Accounts.Membership/member-same-organization-refused"
  test "a member of the same organization is not refused", ctx do
    # The other side of the same policy. Without it, a check that always
    # answered `false` would pass every assertion above.
    assert :ok = withdraw(ctx.bob_grant, ctx.alice)
    refute still_granted?(ctx.bob_grant)
  end

  @tag subject: "Lagrange.Accounts.Membership/member-may-end-their-grant"
  test "a member may end their own grant", ctx do
    assert :ok = withdraw(ctx.bob_grant, ctx.bob)
    refute still_granted?(ctx.bob_grant)
  end

  defp withdraw(grant, actor) do
    grant
    |> reload()
    |> Ash.destroy(action: :withdraw, actor: actor)
  end

  defp still_granted?(grant), do: not is_nil(reload(grant))

  defp reload(grant) do
    Membership
    |> Ash.Query.filter(id == ^grant.id)
    |> Ash.read_one!(authorize?: false)
  end
end
