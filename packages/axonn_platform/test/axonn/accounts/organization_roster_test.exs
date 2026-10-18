# This file graded a contract scenario for `organization-settings` and stopped
# running the day that change was archived. It is here rather than rewritten
# because nothing else in the suite grades this behaviour: a `git grep` over
# `apps/*/test` for the actions it exercises matched no other file.
# `Axonn.OpenspecCheck.ArchivedScenarios` holds the pair together, and
# the `@tag scenario:` lines below are kept so the criterion each assertion
# answers stays readable from the test itself.

defmodule Axonn.Accounts.OrganizationRosterTest do
  @moduledoc """
  `accounts/FR-001/S1` — a member of an organization reads that organization's
  grants.

  Frozen (Principle X). The assertion is that an actor is **admitted**, which
  is the thing counting policies cannot do: a bypass moved above the
  `platform_admin?` line, or a check quietly relaxed, leaves the policy count
  identical.

  No `:real_schemas` tag. `tenant_id` is a plain `:uuid` column on
  `Axonn.Accounts.Membership` and not a `belongs_to` — the resource's moduledoc
  argues why — so a roster needs no provisioned schema, and a generated UUID is
  as real an organization as this resource knows.
  """
  use Axonn.Platform.DataCase, async: true

  alias Axonn.Accounts.Membership
  alias Axonn.Platform.TestSupport.Generators

  setup do
    tenant_id = Ash.UUID.generate()
    {alice, _} = Generators.Accounts.user()
    {bob, _} = Generators.Accounts.user()

    Generators.Accounts.membership(alice, tenant_id)
    Generators.Accounts.membership(bob, tenant_id)

    %{tenant_id: tenant_id, alice: alice, bob: bob}
  end

  @tag scenario: "accounts/FR-001/S1"
  @tag subject: "Axonn.Accounts.Membership/member-sees-grant-referencing-organization"
  test "a member sees every grant referencing the organization", ctx do
    assert {:ok, grants} = roster(ctx.tenant_id, ctx.alice)

    assert Enum.sort(Enum.map(grants, & &1.user_id)) ==
             Enum.sort([ctx.alice.id, ctx.bob.id])
  end

  @tag scenario: "accounts/FR-001/S1"
  @tag subject: "Axonn.Accounts.Membership/member-sees-same-roster-because"
  test "each member sees the same roster, because there is no role", ctx do
    {:ok, from_alice} = roster(ctx.tenant_id, ctx.alice)
    {:ok, from_bob} = roster(ctx.tenant_id, ctx.bob)

    assert Enum.map(from_alice, & &1.id) == Enum.map(from_bob, & &1.id)
  end

  @tag subject: "Axonn.Accounts.Membership/roster-one-organization-organization-members"
  test "the roster is one organization's, not every organization the members are in",
       ctx do
    elsewhere = Ash.UUID.generate()
    Generators.Accounts.membership(ctx.alice, elsewhere)

    assert {:ok, grants} = roster(ctx.tenant_id, ctx.alice)

    assert Enum.all?(grants, &(&1.tenant_id == ctx.tenant_id))
  end

  defp roster(tenant_id, actor) do
    Membership
    |> Ash.Query.for_read(:roster_for_tenant, %{tenant_id: tenant_id}, actor: actor)
    |> Ash.read()
  end
end
