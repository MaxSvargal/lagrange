# This file graded a contract scenario for `organization-settings` and stopped
# running the day that change was archived. It is here rather than rewritten
# because nothing else in the suite grades this behaviour: a `git grep` over
# `apps/*/test` for the actions it exercises matched no other file.
# `Axonn.OpenspecCheck.ArchivedScenarios` holds the pair together, and
# the `@tag scenario:` lines below are kept so the criterion each assertion
# answers stays readable from the test itself.

defmodule Axonn.Accounts.FellowMemberIdentitiesTest do
  @moduledoc """
  `accounts/FR-005/S1` — a member of an organization can name the other members
  of it.

  Frozen (Principle X). SCR-001 is the reason this file exists: `FR-001`'s
  roster is a list of grants, a grant carries a `user_id`, and before this
  change `Axonn.Accounts.User`'s read policy admitted an account to itself
  alone — so the roster the platform authorized could not say who was on it.
  The owner accepted the trade; what is asserted here is that the widening
  bought exactly the thing it was accepted for, and no more.

  ⚠️ **The refusals below are half the requirement, not padding.** A filter
  that matched every account would pass the first test in this file on its own.

  No `:real_schemas` tag: `tenant_id` is a plain `:uuid` column on
  `Axonn.Accounts.Membership`, so a generated UUID is as real an organization
  as these two resources know.
  """
  use Axonn.Platform.DataCase, async: true

  alias Axonn.Accounts.User
  alias Axonn.Platform.TestSupport.Generators

  setup do
    tenant_id = Ash.UUID.generate()
    elsewhere = Ash.UUID.generate()

    {alice, _} = Generators.Accounts.user()
    {bob, _} = Generators.Accounts.user()
    {mallory, _} = Generators.Accounts.user()

    Generators.Accounts.membership(alice, tenant_id)
    Generators.Accounts.membership(bob, tenant_id)
    Generators.Accounts.membership(mallory, elsewhere)

    %{
      tenant_id: tenant_id,
      elsewhere: elsewhere,
      alice: alice,
      bob: bob,
      mallory: mallory
    }
  end

  @tag scenario: "accounts/FR-005/S1"
  @tag subject: "Axonn.Accounts.User/member-reads-account-holding-grant"
  test "a member reads every account holding a grant in the organization", ctx do
    assert {:ok, members} = members_of(ctx.tenant_id, ctx.alice)

    assert Enum.sort(Enum.map(members, & &1.id)) == Enum.sort([ctx.alice.id, ctx.bob.id])
  end

  @tag scenario: "accounts/FR-005/S1"
  @tag subject: "Axonn.Accounts.User/accounts-identified-whole-point-read"
  test "the accounts are identified, which is the whole point of the read", ctx do
    {:ok, members} = members_of(ctx.tenant_id, ctx.alice)
    bob = Enum.find(members, &(&1.id == ctx.bob.id))

    # A row whose identifying fields came back `nil` would satisfy every
    # assertion above and still leave a roster that cannot name anybody.
    assert to_string(bob.email) == to_string(ctx.bob.email)
  end

  @tag subject: "Axonn.Accounts.User/account-holding-two-grants-one"
  test "an account holding two grants in one organization appears once", ctx do
    Generators.Accounts.membership(ctx.bob, ctx.tenant_id)

    {:ok, members} = members_of(ctx.tenant_id, ctx.alice)

    assert Enum.count(members, &(&1.id == ctx.bob.id)) == 1
  end

  @tag subject: "Axonn.Accounts.User/read-one-organization-organization-actor"
  test "the read is one organization's, not every organization the actor is in", ctx do
    Generators.Accounts.membership(ctx.alice, ctx.elsewhere)

    {:ok, members} = members_of(ctx.tenant_id, ctx.alice)

    refute Enum.any?(members, &(&1.id == ctx.mallory.id))
  end

  describe "outside the organization, nothing" do
    @tag scenario: "accounts/FR-005/S1"
    @tag subject: "Axonn.Accounts.User/member-different-organization-told-nothing"
    test "a member of a different organization is told nothing", ctx do
      # Empty rather than refused, and the difference is the shape of the
      # policy rather than an accident: the scoped bypass answers `false`, the
      # actor falls through to `id == ^actor(:id)` — a *filter* check — and the
      # action's own filter then excludes their own row too. MEASURED: `{:ok,
      # []}`. Asserted as what it is; a filter check turning into a refusal, or
      # a refusal into a row, are both changes worth failing on.
      assert {:ok, []} = members_of(ctx.tenant_id, ctx.mallory)
    end

    @tag scenario: "accounts/FR-005/S1"
    @tag subject: "Axonn.Accounts.User/actorless-read-told-nothing"
    test "an actorless read is told nothing", ctx do
      assert {:error, %Ash.Error.Forbidden{}} = members_of(ctx.tenant_id, nil)
    end

    @tag scenario: "accounts/FR-005/S1"
    @tag subject: "Axonn.Accounts.User/non-member-tell-populated-organization"
    test "a non-member cannot tell a populated organization from one that does not exist",
         ctx do
      populated = members_of(ctx.tenant_id, ctx.mallory)
      nonexistent = members_of(Ash.UUID.generate(), ctx.mallory)

      assert populated == nonexistent
    end
  end

  defp members_of(tenant_id, actor) do
    User
    |> Ash.Query.for_read(:for_shared_organization, %{tenant_id: tenant_id}, actor: actor)
    |> Ash.read()
  end
end
