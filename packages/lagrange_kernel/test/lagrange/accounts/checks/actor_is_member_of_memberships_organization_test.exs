defmodule Lagrange.Accounts.Checks.ActorIsMemberOfMembershipsOrganizationTest do
  @moduledoc """
  Task 2.1 — each of the check's two conditions alone fails to authorize.

  The check reads as one call to `Lagrange.Accounts.Binding.member?/2`, which is
  the point: the two conditions the spec names — the actor holds a grant, and
  the row belongs to that same organization — are answered together so that
  neither can be dropped. This file exercises them apart, by constructing the
  cases in which only one holds.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Accounts.Checks.ActorIsMemberOfMembershipsOrganization, as: Check
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    tenant_id = Ash.UUID.generate()
    elsewhere = Ash.UUID.generate()

    {alice, _} = Generators.Accounts.user()
    {mallory, _} = Generators.Accounts.user()
    {stranger, _} = Generators.Accounts.user()

    grant = Generators.Accounts.membership(alice, tenant_id)
    Generators.Accounts.membership(mallory, elsewhere)

    %{grant: grant, alice: alice, mallory: mallory, stranger: stranger}
  end

  @tag subject:
         "Lagrange.Accounts.Checks.ActorIsMemberOfMembershipsOrganization/both-conditions-member-row-organization"
  test "both conditions: a member of the row's organization is authorized", ctx do
    assert authorized?(ctx.alice, ctx.grant)
  end

  @tag subject:
         "Lagrange.Accounts.Checks.ActorIsMemberOfMembershipsOrganization/actor-holds-grant-row-organization"
  test "the actor holds a grant, but not in this row's organization", ctx do
    # Condition one alone. This is `accounts/FR-002/S2` at the check level: a
    # member of somewhere is not a member of everywhere.
    refute authorized?(ctx.mallory, ctx.grant)
  end

  @tag subject:
         "Lagrange.Accounts.Checks.ActorIsMemberOfMembershipsOrganization/row-belongs-organization-actor-member"
  test "the row belongs to an organization, but the actor is a member of none", ctx do
    # Condition two alone — which is not a condition on the actor at all.
    refute authorized?(ctx.stranger, ctx.grant)
  end

  @tag subject: "Lagrange.Accounts.Checks.ActorIsMemberOfMembershipsOrganization/actor-refused"
  test "no actor is refused", ctx do
    refute authorized?(nil, ctx.grant)
  end

  @tag subject:
         "Lagrange.Accounts.Checks.ActorIsMemberOfMembershipsOrganization/context-carrying-changeset-refused"
  test "a context carrying no changeset is refused", ctx do
    refute Check.match?(ctx.alice, %{subject: nil}, [])
  end

  defp authorized?(actor, grant) do
    Check.match?(actor, %{subject: Ash.Changeset.new(grant)}, [])
  end
end
