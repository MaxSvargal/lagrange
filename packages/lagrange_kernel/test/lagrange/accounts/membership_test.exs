defmodule Lagrange.Accounts.MembershipTest do
  @moduledoc """
  The grant, its shape, and the audit record it leaves (017 T018, T013a;
  `FR-010`, `FR-011`, `FR-017`, `SC-007`).

  ## The assertion that would be easy to leave out

  `withdrawal names the organization it ended` is the one that matters. A hard
  destroy hands `ash_events` no input parameters and no changed attributes, so
  the natural implementation — add the extension, write the action, done —
  produces a withdrawal event carrying `record_id` and nothing else, pointing
  at a row the same transaction deleted. **Every grant assertion still passes**,
  and `SC-007` is half-met in a way only somebody reading the events would ever
  notice.

  So the withdrawal is checked for the organization, not merely for existence.
  """
  use Lagrange.Platform.DataCase, async: true
  # guards: unstated -- offboarding a tenant removes its members from the identity store

  require Ash.Query

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Event
  alias Lagrange.Accounts.Membership
  alias Lagrange.Platform.TestSupport.Generators

  defp events_for(record_id) do
    Event
    |> Ash.Query.filter(record_id == ^record_id)
    |> Ash.read!(authorize?: false)
  end

  describe "the grant's shape (FR-010)" do
    @tag subject: "Lagrange.Accounts/carries-role-tier-permission-level"
    test "it carries no role, tier or permission level" do
      # Structural, and adversarial about the specific mistake `004`'s
      # clarification forbids: a nullable `role` column added "for later" would
      # be read by nothing and would make the v2 decision look already taken.
      names = Membership |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name)

      forbidden = Enum.filter(names, &(&1 in [:role, :tier, :permission, :permission_level]))

      assert forbidden == [],
             """
             `Lagrange.Accounts.Membership` declares #{inspect(forbidden)}.

             FR-010 and `004`'s recorded clarification: membership is binary,
             and roles are v2. A column nothing reads is not free -- it is the
             next reader's evidence that the decision was already taken.
             """
    end

    @tag subject: "Lagrange.Accounts/one-user-may-hold-memberships"
    test "one user may hold memberships in several organizations (FR-011)" do
      {user, _password} = Generators.Accounts.user()
      a = Generators.Tenancy.active_tenant()
      b = Generators.Tenancy.active_tenant()

      Generators.Accounts.membership(user, a)
      Generators.Accounts.membership(user, b)

      held =
        user.id
        |> Accounts.memberships_for_user!(actor: user)
        |> Enum.map(& &1.tenant_id)
        |> Enum.sort()

      assert held == Enum.sort([a.id, b.id])
    end

    @tag subject: "Lagrange.Accounts/granting-twice-leaves-one-membership"
    test "granting twice leaves one membership" do
      {user, _password} = Generators.Accounts.user()
      tenant = Generators.Tenancy.active_tenant()

      first = Generators.Accounts.membership(user, tenant)
      second = Generators.Accounts.membership(user, tenant)

      assert first.id == second.id
      assert length(Accounts.memberships_for_user!(user.id, actor: user)) == 1
    end
  end

  describe "who may read a membership" do
    @tag subject: "Lagrange.Accounts/user-reads-their-nobody-else"
    test "a user reads their own and nobody else's" do
      {mine, _password} = Generators.Accounts.user()
      {theirs, _password} = Generators.Accounts.user()
      tenant = Generators.Tenancy.active_tenant()

      Generators.Accounts.membership(mine, tenant)

      assert [_one] = Accounts.memberships_for_user!(mine.id, actor: mine)

      # The same query, asked by somebody else about `mine`. The read policy is
      # a filter, so this is empty rather than forbidden -- which is the right
      # shape: it discloses nothing about whether the membership exists.
      assert [] == Accounts.memberships_for_user!(mine.id, actor: theirs)
    end
  end

  describe "the audit record (FR-017, SC-007)" do
    @tag subject: "Lagrange.Accounts/grant-names-actor-organization-time"
    test "a grant names the actor, the organization and the time" do
      {granter, _password} = Generators.Accounts.user()
      {member, _password} = Generators.Accounts.user()
      tenant = Generators.Tenancy.active_tenant()

      membership =
        Accounts.grant_membership!(member.id, tenant.id, actor: granter, authorize?: false)

      assert [event] = events_for(membership.id)

      assert event.action == :grant
      assert event.action_type == :create
      assert event.resource == Membership

      # Who: the actor, not the subject. These are different users on purpose --
      # a test where the granter and the member are the same person passes
      # against an implementation that records the wrong one.
      assert event.actor_user_id == granter.id
      refute event.actor_user_id == member.id

      # Which organization, and when.
      assert event.metadata["tenant_id"] == tenant.id
      assert event.occurred_at

      # And the grant itself is attributed on the row, not only in the log.
      assert membership.granted_by_id == granter.id
    end

    @tag subject: "Lagrange.Accounts/withdrawal-names-organization-ended"
    test "a withdrawal names the organization it ended in" do
      {granter, _password} = Generators.Accounts.user()
      {member, _password} = Generators.Accounts.user()
      tenant = Generators.Tenancy.active_tenant()

      membership =
        Accounts.grant_membership!(member.id, tenant.id, actor: granter, authorize?: false)

      :ok = Accounts.withdraw_membership!(membership, actor: granter, authorize?: false)

      assert [] == Accounts.memberships_for_user!(member.id, actor: member)

      withdrawal =
        membership.id
        |> events_for()
        |> Enum.find(&(&1.action == :withdraw))

      refute is_nil(withdrawal),
             "the withdrawal wrote no event at all -- FR-017 covers both endings"

      assert withdrawal.action_type == :destroy
      assert withdrawal.actor_user_id == granter.id

      # ⚠️ THE ASSERTION THIS DESCRIBE BLOCK EXISTS FOR.
      #
      # A hard destroy gives `ash_events` no `data` and no `changed_attributes`
      # (`action_wrapper_helpers.ex:69`, `:126`), so without
      # `Membership.Changes.RecordAuditSubject` this field is absent and the
      # organization is unrecoverable -- the row `record_id` names has just
      # been deleted. Every assertion above still passes in that state.
      assert withdrawal.metadata["tenant_id"] == tenant.id,
             """
             The withdrawal event does not name the organization the membership
             ended in.

             `SC-007` requires grants AND withdrawals to be attributable to an
             actor, an organization and a time. The organization cannot come
             from the event's `data` on a destroy -- there is none -- so it
             travels in `metadata`, put there inside the action by
             `Lagrange.Accounts.Membership.Changes.RecordAuditSubject`.
             """

      assert withdrawal.metadata["member_user_id"] == member.id
    end

    @tag subject: "Lagrange.Accounts/grant-user-actor-still-recorded"
    test "a grant with no user actor is still recorded" do
      # The bootstrap case: the first membership in a new organization has no
      # member to attribute it to. Losing the audit row rather than the
      # attribution would be the wrong trade.
      {member, _password} = Generators.Accounts.user()
      tenant = Generators.Tenancy.active_tenant()

      membership = Accounts.grant_membership!(member.id, tenant.id, authorize?: false)

      assert [event] = events_for(membership.id)
      assert is_nil(event.actor_user_id)
      assert is_nil(membership.granted_by_id)
      assert event.metadata["tenant_id"] == tenant.id
    end

    @tag subject: "Lagrange.Accounts/audit-log-readable-member-names"
    test "the audit log is not readable by the member it names" do
      {member, _password} = Generators.Accounts.user()
      tenant = Generators.Tenancy.active_tenant()

      membership = Accounts.grant_membership!(member.id, tenant.id, authorize?: false)

      assert {:error, %Ash.Error.Forbidden{}} =
               Event
               |> Ash.Query.filter(record_id == ^membership.id)
               |> Ash.read(actor: member)
    end
  end

  describe "offboarding an organization (T035, FR-016)" do
    @tag subject: "Lagrange.Accounts/offboarded-organization-grants-end-through"
    test "an offboarded organization's grants end through the action, not around it" do
      # ⚠️ The row count alone passes for `Ash.bulk_destroy`, `delete_all` or an
      # `on_delete: :delete` foreign key, which notify nothing and audit nothing.
      # The broadcast and the event carry this test; the count shows the grants went.
      admin = Generators.Accounts.platform_admin()
      {alice, _password} = Generators.Accounts.user()
      {bob, _password} = Generators.Accounts.user()

      doomed = Generators.Tenancy.active_tenant()
      survivor = Generators.Tenancy.active_tenant()

      alice_grant = Generators.Accounts.membership(alice, doomed)
      bob_grant = Generators.Accounts.membership(bob, doomed)
      Generators.Accounts.membership(alice, survivor)

      # Subscribed *before* the teardown, on each member's own topic, because
      # the topic is keyed by user (`Lagrange.Accounts.topic/1`).
      Phoenix.PubSub.subscribe(Lagrange.Platform.PubSub, Accounts.topic(alice.id))
      Phoenix.PubSub.subscribe(Lagrange.Platform.PubSub, Accounts.topic(bob.id))

      {:ok, doomed} = Lagrange.Tenancy.offboard_tenant(doomed, actor: admin)
      :ok = Lagrange.Tenancy.finalize_offboarding(doomed, actor: admin)

      # Every member of the offboarded organization was told, individually.
      # This is `contracts/membership-events.md` obligation 1 applied to the
      # ending `FR-016` describes: an offboarding that deletes the rows without
      # publishing satisfies every other assertion in this file and leaves each
      # of these people's open sessions serving.
      alice_id = alice.id
      bob_id = bob.id
      doomed_id = doomed.id

      assert_receive {:membership_withdrawn, ^alice_id, ^doomed_id},
                     1_000,
                     """
                     Offboarding ended Alice's grant without publishing it.

                     Nothing in the database notices, and no open session of
                     hers is ever told the organization it is serving was torn
                     down. See `contracts/membership-events.md` obligation 1.
                     """

      assert_receive {:membership_withdrawn, ^bob_id, ^doomed_id},
                     1_000,
                     "Bob's grant ended silently — every member must be told, not just the first"

      # And the ending is attributable — the same standard the
      # single-membership withdrawal above is held to. A row deleted outside
      # the action writes no event at all.
      for {grant, member} <- [{alice_grant, alice}, {bob_grant, bob}] do
        withdrawal = grant.id |> events_for() |> Enum.find(&(&1.action == :withdraw))

        refute is_nil(withdrawal),
               """
               Offboarding ended a grant with no audit record.

               `FR-017` covers both endings, and this is the largest membership
               event the platform produces — an entire organization's grants
               ending at once, with no record of who did it or when.
               """

        assert withdrawal.action_type == :destroy
        assert withdrawal.metadata["tenant_id"] == doomed.id
        assert withdrawal.metadata["member_user_id"] == member.id

        # A platform admin is a bare actor map, not an `Lagrange.Accounts.User`
        # row, and `Lagrange.Accounts.Event`'s `persist_actor_primary_key` records
        # only users. The event is kept without attribution.
        #
        # ⚠️ Deliberately `nil`, and asserted so the gap is not rediscovered as a defect.
        assert is_nil(withdrawal.actor_user_id)
      end

      # No dangling grant. Asked with `authorize?: false` so this is
      # about rows rather than about what anybody may read.
      assert [] == Accounts.memberships_in!(doomed.id, authorize?: false)

      # And only that organization's. An offboarding that took every grant in
      # the table would pass every assertion above.
      assert [remaining] = Accounts.memberships_for_user!(alice.id, actor: alice)
      assert remaining.tenant_id == survivor.id
      assert [] == Accounts.memberships_for_user!(bob.id, actor: bob)
    end
  end
end
