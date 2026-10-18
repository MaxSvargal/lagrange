# This file graded a contract scenario for `organization-settings` and stopped
# running the day that change was archived. It is here rather than rewritten
# because nothing else in the suite grades this behaviour: a `git grep` over
# `apps/*/test` for the actions it exercises matched no other file.
# `Axonn.OpenspecCheck.ArchivedScenarios` holds the pair together, and
# the `@tag scenario:` lines below are kept so the criterion each assertion
# answers stays readable from the test itself.

defmodule Axonn.Accounts.ScopedEventReadTest do
  @moduledoc """
  `accounts/FR-003/S2` — the scoped read of the audit log returns every act of
  one organization, including the acts whose subject row is deleted, and
  nothing of another organization's.

  ⚠️ **An empty result must fail this file**: a filter matching nothing looks
  scoped, so every test asserts what IS returned first.
  """
  use Axonn.Platform.DataCase, async: true

  require Ash.Query

  alias Axonn.Accounts.Event
  alias Axonn.Accounts.Membership
  alias Axonn.Platform.TestSupport.Generators

  setup do
    ours = Ash.UUID.generate()
    theirs = Ash.UUID.generate()

    {alice, _} = Generators.Accounts.user()
    {bob, _} = Generators.Accounts.user()
    {mallory, _} = Generators.Accounts.user()
    {victim, _} = Generators.Accounts.user()

    Generators.Accounts.membership(alice, ours)
    bob_grant = Generators.Accounts.membership(bob, ours)

    Generators.Accounts.membership(mallory, theirs)
    victim_grant = Generators.Accounts.membership(victim, theirs)

    # A destroyed subject in each organization. This is the case the spec's D3
    # is about: after these two lines the rows `record_id` points at are gone.
    :ok = withdraw(bob_grant, alice)
    :ok = withdraw(victim_grant, mallory)

    %{
      ours: ours,
      theirs: theirs,
      alice: alice,
      bob: bob,
      mallory: mallory,
      victim: victim,
      bob_grant: bob_grant,
      victim_grant: victim_grant
    }
  end

  @tag scenario: "accounts/FR-003/S2"
  @tag subject: "Axonn.Accounts.Event/withdrawal-destroyed-grant-returned"
  test "the withdrawal of a destroyed grant is returned", ctx do
    {:ok, events} = for_tenant(ctx.ours, ctx.alice)

    withdrawals = Enum.filter(events, &(&1.action == :withdraw))

    assert [withdrawal] = withdrawals
    assert withdrawal.record_id == ctx.bob_grant.id
    assert withdrawal.metadata["member_user_id"] == ctx.bob.id
    assert withdrawal.actor_user_id == ctx.alice.id

    # The row it names is gone, which is why the log had to answer at all.
    assert is_nil(reload(ctx.bob_grant))
  end

  @tag scenario: "accounts/FR-003/S2"
  @tag subject: "Axonn.Accounts.Event/act-asked-organization-returned"
  test "every act of the asked-for organization is returned", ctx do
    {:ok, events} = for_tenant(ctx.ours, ctx.alice)

    # Two grants and one withdrawal. Non-empty, and specifically these.
    assert Enum.sort(Enum.map(events, & &1.action)) == [:grant, :grant, :withdraw]

    assert Enum.all?(events, &(&1.metadata["tenant_id"] == ctx.ours))
  end

  @tag scenario: "accounts/FR-003/S2"
  @tag subject: "Axonn.Accounts.Event/nothing-other-organization-returned"
  test "nothing of the other organization's is returned", ctx do
    {:ok, events} = for_tenant(ctx.ours, ctx.alice)
    record_ids = Enum.map(events, & &1.record_id)

    refute ctx.victim_grant.id in record_ids
    refute Enum.any?(events, &(&1.metadata["member_user_id"] == ctx.victim.id))

    # And the same read, asked the other question by the other organization's
    # member, returns that organization's acts rather than nothing.
    {:ok, theirs} = for_tenant(ctx.theirs, ctx.mallory)
    assert Enum.sort(Enum.map(theirs, & &1.action)) == [:grant, :grant, :withdraw]
    assert Enum.all?(theirs, &(&1.metadata["tenant_id"] == ctx.theirs))
  end

  @tag subject: "Axonn.Accounts.Event/newest-act-first"
  test "the newest act is first", ctx do
    {:ok, events} = for_tenant(ctx.ours, ctx.alice)

    assert %{action: :withdraw} = hd(events)
    assert events == Enum.sort_by(events, & &1.occurred_at, {:desc, DateTime})
  end

  describe "the widening reaches this action only" do
    @tag subject: "Axonn.Accounts.Event/member-another-organization-told-nothing"
    test "a member of another organization is told nothing about ours", ctx do
      # Refusal, not an empty list. This log has no general read policy — the
      # two bypasses are the only ways in — so a caller the scoped bypass does
      # not admit falls through to Ash's default and is forbidden. Asserted as
      # refusal rather than normalised away: turning it into `{:ok, []}` later
      # would be a real change in what the log discloses.
      assert {:error, %Ash.Error.Forbidden{}} = for_tenant(ctx.ours, ctx.mallory)

      # And an organization that does not exist refuses identically, so the
      # refusal does not report whether ours has any acts.
      assert {:error, %Ash.Error.Forbidden{}} =
               for_tenant(Ash.UUID.generate(), ctx.mallory)
    end

    @tag subject: "Axonn.Accounts.Event/actorless-scoped-read-refused"
    test "an actorless scoped read is refused", ctx do
      assert {:error, %Ash.Error.Forbidden{}} = for_tenant(ctx.ours, nil)
    end

    @tag subject: "Axonn.Accounts.Event/general-read-still-admits-platform"
    test "the general read still admits the platform operator only", ctx do
      assert {:error, %Ash.Error.Forbidden{}} =
               Event |> Ash.Query.for_read(:read, %{}, actor: ctx.alice) |> Ash.read()

      assert {:ok, [_ | _]} =
               Event
               |> Ash.Query.for_read(:read, %{}, actor: Generators.Accounts.platform_admin())
               |> Ash.read()
    end
  end

  defp for_tenant(tenant_id, actor) do
    Event
    |> Ash.Query.for_read(:for_tenant, %{tenant_id: tenant_id}, actor: actor)
    |> Ash.read()
  end

  defp withdraw(grant, actor) do
    grant
    |> reload()
    |> Ash.destroy(action: :withdraw, actor: actor)
  end

  defp reload(grant) do
    Membership
    |> Ash.Query.filter(id == ^grant.id)
    |> Ash.read_one!(authorize?: false)
  end
end
