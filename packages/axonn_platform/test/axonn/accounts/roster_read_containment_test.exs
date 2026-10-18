# This file graded a contract scenario for `organization-settings` and stopped
# running the day that change was archived. It is here rather than rewritten
# because nothing else in the suite grades this behaviour: a `git grep` over
# `apps/*/test` for the actions it exercises matched no other file.
# `Axonn.OpenspecCheck.ArchivedScenarios` holds the pair together, and
# the `@tag scenario:` lines below are kept so the criterion each assertion
# answers stays readable from the test itself.

defmodule Axonn.Accounts.RosterReadContainmentTest do
  @moduledoc """
  `accounts/FR-001/S2` — the widening reaches one question and no other.

  Frozen (Principle X). This is the regression the change is classified
  critical for. `Axonn.Accounts.Membership` gained a `bypass` admitting an
  organization's members to `roster_for_tenant`; the risk is not that the
  bypass is wrong but that it is *general* — a bypass placed above the
  `platform_admin?` line, or written against `action_type(:read)` instead of
  one action, widens `for_user`, `for_user_in_tenant` and `for_tenant` at the
  same time, and `for_tenant` is the read
  `Axonn.Accounts.TenantLifecycle` performs.

  ⚠️ **Asserted per action, never by counting policies**: a policy list of the
  same length can authorize anyone.

  Each read below is exercised with the actor it must admit and the actors it
  must not.
  """
  use Axonn.Platform.DataCase, async: true

  alias Axonn.Accounts.Membership
  alias Axonn.Platform.TestSupport.Generators

  setup do
    tenant_id = Ash.UUID.generate()
    other_tenant_id = Ash.UUID.generate()

    {alice, _} = Generators.Accounts.user()
    {bob, _} = Generators.Accounts.user()
    {carol, _} = Generators.Accounts.user()

    alice_grant = Generators.Accounts.membership(alice, tenant_id)
    bob_grant = Generators.Accounts.membership(bob, tenant_id)
    Generators.Accounts.membership(carol, other_tenant_id)

    %{
      tenant_id: tenant_id,
      other_tenant_id: other_tenant_id,
      alice: alice,
      bob: bob,
      carol: carol,
      alice_grant: alice_grant,
      bob_grant: bob_grant
    }
  end

  describe "the roster read itself" do
    @tag scenario: "accounts/FR-001/S2"
    @tag subject: "Axonn.Accounts.Membership/member-different-organization-learns-nothing"
    test "a member of a different organization learns nothing", ctx do
      assert {:ok, []} = roster(ctx.tenant_id, ctx.carol)
    end

    @tag scenario: "accounts/FR-001/S2"
    @tag subject: "Axonn.Accounts.Membership/actorless-read-learns-nothing"
    test "an actorless read learns nothing", ctx do
      # Refused rather than empty, and both are "nothing": with no actor the
      # bypass check answers `false` and the read policy's `^actor(:id)` has no
      # value to compare, so Ash forbids the read outright. Asserted as the
      # error rather than normalised to `[]`, because a refusal turning into an
      # empty list would be a change in behaviour worth failing on.
      assert {:error, %Ash.Error.Forbidden{}} = roster(ctx.tenant_id, nil)
    end

    @tag subject: "Axonn.Accounts.Membership/non-member-tell-populated-organization"
    test "a non-member cannot tell a populated organization from one that does not exist",
         ctx do
      populated = roster(ctx.tenant_id, ctx.carol)
      nonexistent = roster(Ash.UUID.generate(), ctx.carol)

      assert populated == nonexistent
    end
  end

  describe "for_user admits exactly whom it admitted before" do
    @tag scenario: "accounts/FR-001/S2"
    @tag subject: "Axonn.Accounts.Membership/member-same-organization-gain-another"
    test "a member of the same organization does not gain another member's grants", ctx do
      # Before this change: `user_id == ^actor(:id)` filtered this to nothing.
      # Being Bob's fellow member must not have changed that.
      assert {:ok, []} = for_user(ctx.bob.id, ctx.alice)
    end

    @tag subject: "Axonn.Accounts.Membership/user-themselves-still-reads-their"
    test "the user themselves still reads their own", ctx do
      assert {:ok, [%{id: id}]} = for_user(ctx.alice.id, ctx.alice)
      assert id == ctx.alice_grant.id
    end

    @tag subject: "Axonn.Accounts.Membership/actorless-read-still-reads-nothing"
    test "an actorless read still reads nothing", ctx do
      assert {:error, %Ash.Error.Forbidden{}} = for_user(ctx.alice.id, nil)
    end
  end

  describe "for_user_in_tenant admits exactly whom it admitted before" do
    @tag scenario: "accounts/FR-001/S2"
    @tag subject: "Axonn.Accounts.Membership/fellow-member-still-fetch-another"
    test "a fellow member still cannot fetch another member's grant", ctx do
      assert {:ok, nil} = for_user_in_tenant(ctx.bob.id, ctx.tenant_id, ctx.alice)
    end

    @tag subject: "Axonn.Accounts.Membership/user-themselves-still-fetches-their"
    test "the user themselves still fetches their own", ctx do
      assert {:ok, %{id: id}} = for_user_in_tenant(ctx.alice.id, ctx.tenant_id, ctx.alice)
      assert id == ctx.alice_grant.id
    end

    @tag subject: "Axonn.Accounts.Membership/actorless-read-still-fetches-nothing"
    test "an actorless read still fetches nothing", ctx do
      assert {:error, %Ash.Error.Forbidden{}} =
               for_user_in_tenant(ctx.alice.id, ctx.tenant_id, nil)
    end
  end

  describe "for_tenant admits exactly whom it admitted before" do
    @tag scenario: "accounts/FR-001/S2"
    @tag subject: "Axonn.Accounts.Membership/member-still-sees-their-row"
    test "a member still sees only their own row through the offboarding read", ctx do
      # This is the read `Axonn.Accounts.TenantLifecycle` performs, and the comment
      # above it in `membership.ex` says it is not a roster. If this returns
      # both grants, the widening escaped its action.
      assert {:ok, [%{id: id}]} = for_tenant(ctx.tenant_id, ctx.alice)
      assert id == ctx.alice_grant.id
    end

    @tag subject: "Axonn.Accounts.Membership/member-another-organization-still-sees"
    test "a member of another organization still sees nothing", ctx do
      assert {:ok, []} = for_tenant(ctx.tenant_id, ctx.carol)
    end

    @tag subject: "Axonn.Accounts.Membership/actorless-read-still-sees-nothing"
    test "an actorless read still sees nothing", ctx do
      assert {:error, %Ash.Error.Forbidden{}} = for_tenant(ctx.tenant_id, nil)
    end

    @tag subject: "Axonn.Accounts.Membership/platform-operator-still-sees-whole"
    test "the platform operator still sees the whole organization", ctx do
      assert {:ok, grants} = for_tenant(ctx.tenant_id, Generators.Accounts.platform_admin())

      assert Enum.sort(Enum.map(grants, & &1.id)) ==
               Enum.sort([ctx.alice_grant.id, ctx.bob_grant.id])
    end
  end

  defp roster(tenant_id, actor) do
    Membership
    |> Ash.Query.for_read(:roster_for_tenant, %{tenant_id: tenant_id}, actor: actor)
    |> Ash.read()
  end

  defp for_user(user_id, actor) do
    Membership
    |> Ash.Query.for_read(:for_user, %{user_id: user_id}, actor: actor)
    |> Ash.read()
  end

  defp for_user_in_tenant(user_id, tenant_id, actor) do
    Membership
    |> Ash.Query.for_read(
      :for_user_in_tenant,
      %{user_id: user_id, tenant_id: tenant_id},
      actor: actor
    )
    |> Ash.read_one()
  end

  defp for_tenant(tenant_id, actor) do
    Membership
    |> Ash.Query.for_read(:for_tenant, %{tenant_id: tenant_id}, actor: actor)
    |> Ash.read()
  end
end
