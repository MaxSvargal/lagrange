# This file graded a contract scenario for `organization-settings` and stopped
# running the day that change was archived. It is here rather than rewritten
# because nothing else in the suite grades this behaviour: a `git grep` over
# `apps/*/test` for the actions it exercises matched no other file.
# `Axonn.OpenspecCheck.ArchivedScenarios` holds the pair together, and
# the `@tag scenario:` lines below are kept so the criterion each assertion
# answers stays readable from the test itself.

defmodule Axonn.Accounts.MembershipWithdrawalAuditTest do
  @moduledoc """
  `accounts/FR-002/S1` — a member of an organization ends a grant referencing
  it, and the ending is recorded.

  Frozen (Principle X). Two claims, and the second is the one that decays
  quietly: the audit row must name **who**, **which organization** and
  **when**, and it must do so for an act that leaves nothing behind. A
  withdrawal is a hard destroy — no `data`, no `changed_attributes`, and a
  `record_id` pointing at a row the same transaction deleted — so the
  organization is read from the event's `metadata`, written by
  `Axonn.Accounts.Membership.Changes.RecordAuditSubject`.

  ⚠️ **Nothing here reads the withdrawn row**: it does not exist, so an
  assertion that fetched it would measure nothing.
  """
  use Axonn.Platform.DataCase, async: true

  require Ash.Query

  alias Axonn.Accounts.Event
  alias Axonn.Accounts.Membership
  alias Axonn.Platform.TestSupport.Generators

  setup do
    tenant_id = Ash.UUID.generate()
    {alice, _} = Generators.Accounts.user()
    {bob, _} = Generators.Accounts.user()

    Generators.Accounts.membership(alice, tenant_id)
    bob_grant = Generators.Accounts.membership(bob, tenant_id)

    %{tenant_id: tenant_id, alice: alice, bob: bob, bob_grant: bob_grant}
  end

  @tag scenario: "accounts/FR-002/S1"
  @tag subject: "Axonn.Accounts.Membership/grant-gone"
  test "the grant is gone", ctx do
    assert :ok = withdraw(ctx.bob_grant, ctx.alice)

    # Read as Bob, through the action that answers "am I still bound here" —
    # the question every mount and every reconnect asks.
    assert {:ok, nil} =
             Membership
             |> Ash.Query.for_read(
               :for_user_in_tenant,
               %{user_id: ctx.bob.id, tenant_id: ctx.tenant_id},
               actor: ctx.bob
             )
             |> Ash.read_one()
  end

  @tag scenario: "accounts/FR-002/S1"
  @tag subject: "Axonn.Accounts.Membership/audit-row-names-withdrew-organization"
  test "the audit row names who withdrew it, which organization, and when", ctx do
    before = DateTime.utc_now()
    assert :ok = withdraw(ctx.bob_grant, ctx.alice)

    assert %{} = event = withdrawal_event(ctx.bob_grant.id)

    # who — the person who performed the act, not its subject.
    assert event.actor_user_id == ctx.alice.id

    # which organization — from `metadata`, which is the only place a hard
    # destroy leaves it.
    assert event.metadata["tenant_id"] == ctx.tenant_id

    # and, so the row is distinguishable from the grant's own event, whose
    # grant it was.
    assert event.metadata["member_user_id"] == ctx.bob.id

    # when.
    assert DateTime.compare(event.occurred_at, before) in [:gt, :eq]
  end

  @tag scenario: "accounts/FR-002/S1"
  @tag subject: "Axonn.Accounts.Membership/organization-recoverable-log-alone"
  test "the organization is recoverable from the log alone", ctx do
    assert :ok = withdraw(ctx.bob_grant, ctx.alice)

    event = withdrawal_event(ctx.bob_grant.id)

    # `data` and `changed_attributes` are both empty for a hard destroy. This
    # asserts the emptiness rather than assuming it, because the day one of
    # them stops being empty is the day someone reasonably concludes the
    # metadata is redundant.
    assert event.data in [nil, %{}]
    assert event.changed_attributes in [nil, %{}]
    assert event.metadata["tenant_id"] == ctx.tenant_id
  end

  defp withdraw(grant, actor) do
    Membership
    |> Ash.Query.filter(id == ^grant.id)
    |> Ash.read_one!(authorize?: false)
    |> Ash.destroy(action: :withdraw, actor: actor)
  end

  # Read as the platform operator: `Axonn.Accounts.Event`'s only policy is the
  # `platform_admin?` bypass, and this change does not alter that. What a
  # member may read of the log is `accounts/FR-003`, graded elsewhere.
  defp withdrawal_event(record_id) do
    Event
    |> Ash.Query.filter(record_id == ^record_id and action == "withdraw")
    |> Ash.read_one!(actor: Generators.Accounts.platform_admin())
  end
end
