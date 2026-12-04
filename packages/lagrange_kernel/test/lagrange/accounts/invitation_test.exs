defmodule Lagrange.Accounts.InvitationTest do
  @moduledoc """
  Invitations: issued to an address, accepted once, refused three ways
  (`FR-012`–`FR-014`, `FR-017`, `SC-009`).

  **The race.** `Lagrange.Accounts.Membership`'s `:grant` upserts on
  `(user_id, tenant_id)`, so "exactly one membership" stays green with no
  arbitration at all. The oracle is the number of successful accepts:
  exactly one `{:ok, _}`, the rest refused.

  **The refusals.** Each refusal is asserted on its own `reason`, beside a
  positive control: the same invitation and acceptor with one fact changed,
  succeeding.

  The serial baseline reuses one in-memory struct across all eight calls, so it
  also guards against a stale-struct check-then-act.

  mutant: delete the `Ash.Changeset.filter` arbitration -> red on the serial baseline and the concurrent test.
  mutant: check-then-act on a re-read row in a `before_action` hook -> red on the eight-accept test only.

  ## Why `:real_schemas`

  `Lagrange.Platform.DataCase`'s default mode wraps the test in one transaction on one
  connection, and every `Task` inside it checks out that connection, so the race
  would contend nowhere. Without the tag the second mutant passes every test.
  """
  # Sync: shared_sandbox -- the :real_schemas sweep truncates every public table.
  use Lagrange.Platform.DataCase, async: false

  import Swoosh.TestAssertions

  require Ash.Query

  @moduletag :real_schemas

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Event
  alias Lagrange.Accounts.Invitation
  alias Lagrange.Accounts.Membership
  alias Lagrange.Accounts.User
  alias Lagrange.Tenancy
  alias Lagrange.Platform.TestSupport.Generators

  defp events_for(record_id) do
    Event
    |> Ash.Query.filter(record_id == ^record_id)
    |> Ash.read!(authorize?: false)
  end

  defp memberships_of(user, tenant) do
    Membership
    |> Ash.Query.filter(user_id == ^user.id and tenant_id == ^tenant.id)
    |> Ash.read!(authorize?: false)
  end

  defp accounts_for(email) do
    User
    |> Ash.Query.filter(email == ^email)
    |> Ash.read!(authorize?: false)
  end

  # An organization with one member who may issue invitations, plus an
  # invited person who already holds an account. The invited address and the
  # account's address are the same on purpose: accepting is performed by the
  # account that holds the invited address, which is what `FR-014` is about.
  #
  # ⚠️ Registering sends a confirmation mail, and `assert_email_sent` takes the
  # oldest message, so without this the assertions check a confirmation mail.
  #
  # Identity mail is enqueued to `oban_jobs`: drain first, then flush; flushing
  # alone leaves jobs to be drained later, on top of the invitation.
  defp settle_emails do
    drain_identity_mail()
    flush_emails()
  end

  # `testing: :manual` in `config/test.exs`, so nothing runs a job unless a test
  # asks. Draining is what stands in for the queue that a deployment runs.
  defp drain_identity_mail do
    Oban.drain_queue(queue: :effects)
    Oban.drain_queue(queue: :identity_mail)
  end

  defp flush_emails do
    receive do
      {:email, _email} -> flush_emails()
    after
      0 -> :ok
    end
  end

  defp organization_with_member(_context) do
    tenant = Generators.Tenancy.active_tenant()
    {inviter, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(inviter, tenant)

    invited_email = "invited-#{System.unique_integer([:positive])}@example.test"
    {invitee, _password} = Generators.Accounts.user(email: invited_email)

    %{tenant: tenant, inviter: inviter, invitee: invitee, invited_email: invited_email}
  end

  defp invite(ctx, overrides \\ %{}) do
    Accounts.invite!(ctx.invited_email, ctx.tenant.id, overrides, actor: ctx.inviter)
  end

  describe "the invitation's shape (T029, FR-012, FR-013)" do
    setup :organization_with_member

    @tag subject: "Lagrange.Accounts/addressed-email-address-account"
    test "it is addressed to an email address, not to an account" do
      # Structural, and adversarial about the specific mistake: a `user_id`
      # here would make the resource unable to invite somebody who has no
      # account yet, and the workaround -- creating a shell account at
      # invitation time -- is exactly the second account `FR-014` forbids.
      names = Invitation |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name)

      assert :email in names
      refute :user_id in names
    end

    @tag subject: "Lagrange.Accounts/names-exactly-one-organization-takes"
    test "it names exactly one organization, and accepting takes no organization" do
      # Contract term 1: "the organization is fixed when the invitation is
      # issued and is not a parameter of accepting." A `tenant_id` argument on
      # `:accept` would let a holder of any link pick their organization.
      assert :tenant_id in (Invitation |> Ash.Resource.Info.attributes() |> Enum.map(& &1.name))

      accept_arguments =
        Invitation
        |> Ash.Resource.Info.action(:accept)
        |> Map.fetch!(:arguments)
        |> Enum.map(& &1.name)

      assert accept_arguments == []
    end

    @tag subject: "Lagrange.Accounts/carries-time-bound-record-use"
    test "it carries a time bound and a record of use", ctx do
      invitation = invite(ctx)

      assert invitation.expires_at
      assert DateTime.compare(invitation.expires_at, DateTime.utc_now()) == :gt
      assert is_nil(invitation.accepted_at)
    end

    @tag subject: "Lagrange.Accounts/issuing-member-recorded-organization-one"
    test "the issuing member is recorded, and the organization is the one they named", ctx do
      invitation = invite(ctx)

      assert invitation.invited_by_id == ctx.inviter.id
      assert invitation.tenant_id == ctx.tenant.id
      assert to_string(invitation.email) == ctx.invited_email
    end

    @tag subject: "Lagrange.Accounts/non-member-may-invite-organization"
    test "a non-member may not invite into an organization (FR-012)", ctx do
      {stranger, _password} = Generators.Accounts.user()

      assert {:error, %Ash.Error.Forbidden{}} =
               Accounts.invite(ctx.invited_email, ctx.tenant.id, actor: stranger)
    end
  end

  describe "delivery over the existing mail path (T033)" do
    setup :organization_with_member

    @tag subject: "Lagrange.Accounts/issuing-invitation-sends-address-names"
    test "issuing an invitation sends it to the address it names", ctx do
      settle_emails()
      invitation = invite(ctx)
      drain_identity_mail()

      assert_email_sent(fn email ->
        assert {_name, address} = hd(email.to)
        assert address == ctx.invited_email
        assert email.html_body =~ invitation.id
        assert email.html_body =~ ctx.tenant.name
      end)
    end

    @tag subject: "Lagrange.Accounts/link-absolute-built-without-phoenix"
    test "the link is absolute and built without a Phoenix endpoint", ctx do
      # `:acme` has no endpoint and must never depend on `:acme_web` to get
      # one (`Lagrange.Accounts.IdentityUrl`). Asserting the configured base
      # appears is what would catch a later "improvement" to `url(~p"…")`.
      settle_emails()
      invitation = invite(ctx)
      drain_identity_mail()
      base = Lagrange.Accounts.IdentityUrl.base_url()

      assert_email_sent(fn email ->
        assert email.html_body =~ "#{base}/invitations/#{invitation.id}"
      end)
    end

    @tag subject: "Lagrange.Accounts/mail-names-inviter-organization-readable-expiry"
    test "the mail names who invited, to which organization, and a readable expiry", ctx do
      settle_emails()
      expires_at = ~U[2026-10-18 06:54:24.755640Z]
      invite(ctx, %{expires_at: expires_at})
      drain_identity_mail()
      inviter = to_string(ctx.inviter.email)

      assert_email_sent(fn email ->
        refute email.html_body =~ "755640"
        assert email.subject == "#{inviter} invited you to #{ctx.tenant.name}"
        assert email.html_body =~ "<strong>#{inviter}</strong> invited you to join"
        assert email.html_body =~ "<strong>#{ctx.tenant.name}</strong>"
        assert email.html_body =~ "expires on 18 October 2026 at 06:54 UTC"
      end)
    end
  end

  describe "accepting creates the membership (T030, T031, FR-014)" do
    setup :organization_with_member

    @tag subject: "Lagrange.Accounts/invited-account-gains-membership-invited"
    test "the invited account gains a membership in the invited organization", ctx do
      invitation = invite(ctx)

      assert {:ok, accepted} = Accounts.accept_invitation(invitation, actor: ctx.invitee)
      assert accepted.accepted_at

      assert [membership] = memberships_of(ctx.invitee, ctx.tenant)
      assert membership.user_id == ctx.invitee.id
      assert membership.tenant_id == ctx.tenant.id
    end

    @tag scenario: "accounts/FR-078/S1"
    @tag subject: "Lagrange.Accounts/address-already-account-gains-membership"
    test "an address that already has an account gains a membership, not a second account", ctx do
      # `FR-014` in the form that can fail. Accepting has no path that creates
      # an `Lagrange.Accounts.User`; this is what keeps that absence from being
      # quietly filled in by a later "helpful" change.
      before_accounts = accounts_for(ctx.invited_email)
      assert [existing] = before_accounts
      total_before = Ash.count!(User, authorize?: false)

      invitation = invite(ctx)
      assert {:ok, _accepted} = Accounts.accept_invitation(invitation, actor: ctx.invitee)

      assert [same] = accounts_for(ctx.invited_email)
      assert same.id == existing.id
      assert Ash.count!(User, authorize?: false) == total_before

      assert [membership] = memberships_of(ctx.invitee, ctx.tenant)
      assert membership.user_id == existing.id
    end

    @tag subject: "Lagrange.Accounts/invitation-outlives-issuer-membership-contract"
    test "an invitation outlives its issuer's membership (contract term 7)", ctx do
      # Deliberately checked, because the opposite rule is equally defensible
      # and would be an accident rather than a decision if nothing asserted it.
      invitation = invite(ctx)

      [issuer_membership] = memberships_of(ctx.inviter, ctx.tenant)
      :ok = Accounts.withdraw_membership!(issuer_membership, authorize?: false)

      assert {:ok, _accepted} = Accounts.accept_invitation(invitation, actor: ctx.invitee)
      assert [_membership] = memberships_of(ctx.invitee, ctx.tenant)
    end

    @tag subject: "Lagrange.Accounts/somebody-invited-address-accept"
    test "somebody who is not the invited address cannot accept", ctx do
      invitation = invite(ctx)
      {stranger, _password} = Generators.Accounts.user()

      assert {:error, _error} = Accounts.accept_invitation(invitation, actor: stranger)

      # Refused, and nothing happened: no grant for the stranger, no grant for
      # the invited person, and the invitation still unused. Asserting only the
      # error would pass against an implementation that granted first.
      assert [] == memberships_of(stranger, ctx.tenant)
      assert [] == memberships_of(ctx.invitee, ctx.tenant)
      assert is_nil(Ash.get!(Invitation, invitation.id, authorize?: false).accepted_at)
    end
  end

  describe "refusal: already accepted (T030, contract term 2, SC-009)" do
    setup :organization_with_member

    @tag subject: "Lagrange.Accounts/second-refused-already-accepted"
    test "the second accept is refused with `:already_accepted`", ctx do
      invitation = invite(ctx)

      assert {:ok, accepted} = Accounts.accept_invitation(invitation, actor: ctx.invitee)
      assert {:error, error} = Accounts.accept_invitation(accepted, actor: ctx.invitee)

      assert Invitation.refusal(error) == :already_accepted,
             """
             A replayed accept must be refused as `:already_accepted`, not
             as a generic invalid invitation. Contract term 4: collapsing this
             with `:expired` makes the most common support question -- "was I
             too late, or has somebody already used this?" -- unanswerable.

             Got: #{inspect(error)}
             """
    end

    @tag subject: "Lagrange.Accounts/accepting-twice-leaves-exactly-one"
    test "accepting twice leaves exactly one membership (SC-009)", ctx do
      invitation = invite(ctx)

      assert {:ok, accepted} = Accounts.accept_invitation(invitation, actor: ctx.invitee)
      assert {:error, _refused} = Accounts.accept_invitation(accepted, actor: ctx.invitee)

      assert [_one] = memberships_of(ctx.invitee, ctx.tenant)
    end
  end

  describe "refusal: expired (T030, contract term 3)" do
    setup :organization_with_member

    @tag subject: "Lagrange.Accounts/expired-invitation-refused-expired"
    test "an expired invitation is refused with `:expired`", ctx do
      invitation = invite(ctx, %{expires_at: DateTime.add(DateTime.utc_now(), -60, :second)})

      assert {:error, error} = Accounts.accept_invitation(invitation, actor: ctx.invitee)
      assert Invitation.refusal(error) == :expired
    end

    @tag subject: "Lagrange.Accounts/expired-invitation-creates-membership"
    test "an expired invitation creates no membership", ctx do
      # Contract term 3 states this separately from the refusal, because an
      # implementation that refuses *after* granting satisfies the assertion
      # above and leaves the grant behind.
      invitation = invite(ctx, %{expires_at: DateTime.add(DateTime.utc_now(), -60, :second)})

      assert {:error, _refused} = Accounts.accept_invitation(invitation, actor: ctx.invitee)
      assert [] == memberships_of(ctx.invitee, ctx.tenant)
    end

    @tag subject: "Lagrange.Accounts/same-invitation-unexpired-accepted"
    test "🔒 the same invitation, unexpired, is accepted", ctx do
      # The positive control. Without it, an implementation that refuses every
      # accepting passes both tests above.
      invitation = invite(ctx, %{expires_at: DateTime.add(DateTime.utc_now(), 60, :second)})

      assert {:ok, _accepted} = Accounts.accept_invitation(invitation, actor: ctx.invitee)
      assert [_one] = memberships_of(ctx.invitee, ctx.tenant)
    end
  end

  describe "refusal: the organization is not active (T030, contract term 5)" do
    setup :organization_with_member

    @tag subject: "Lagrange.Accounts/suspended-organization-refuses-state-reason"
    test "a suspended organization refuses with its own state as the reason", ctx do
      invitation = invite(ctx)

      Tenancy.suspend_tenant!(ctx.tenant, "unpaid", actor: Generators.Accounts.platform_admin())

      assert {:error, error} = Accounts.accept_invitation(invitation, actor: ctx.invitee)

      assert Invitation.refusal(error) == :tenant_suspended,
             """
             Contract term 5: accepting into an organization that has left
             `active` is refused "with the organization's state as the reason",
             in `002`'s vocabulary -- the same words `Lagrange.Scope` and
             `Lagrange.Accounts.Binding` already use, so `FR-031`'s two causes stay
             distinguishable to whoever reads the events.

             Got: #{inspect(error)}
             """

      assert [] == memberships_of(ctx.invitee, ctx.tenant)
    end

    @tag subject: "Lagrange.Accounts/offboarding-organization-refuses-different-reason"
    test "an offboarding organization refuses with a different reason again", ctx do
      invitation = invite(ctx)

      Tenancy.offboard_tenant!(ctx.tenant, actor: Generators.Accounts.platform_admin())

      assert {:error, error} = Accounts.accept_invitation(invitation, actor: ctx.invitee)
      assert Invitation.refusal(error) == :tenant_offboarding
      assert [] == memberships_of(ctx.invitee, ctx.tenant)
    end

    @tag subject: "Lagrange.Accounts/three-refusals-three-different-values"
    test "🔒 the three refusals are three different values", ctx do
      # The whole of contract term 4, asserted directly rather than inferred
      # from three tests that each happen to pass. A resource that returned one
      # reason for everything would satisfy each test above in isolation only
      # if that reason happened to be the one it expected -- this fails
      # immediately.
      expired =
        Accounts.accept_invitation(
          invite(ctx, %{expires_at: DateTime.add(DateTime.utc_now(), -60, :second)}),
          actor: ctx.invitee
        )

      replayed_invitation = invite(ctx)
      {:ok, accepted} = Accounts.accept_invitation(replayed_invitation, actor: ctx.invitee)
      replayed = Accounts.accept_invitation(accepted, actor: ctx.invitee)

      suspended_invitation = invite(ctx)
      Tenancy.suspend_tenant!(ctx.tenant, "unpaid", actor: Generators.Accounts.platform_admin())
      suspended = Accounts.accept_invitation(suspended_invitation, actor: ctx.invitee)

      reasons =
        Enum.map([expired, replayed, suspended], fn {:error, error} ->
          Invitation.refusal(error)
        end)

      assert reasons == [:expired, :already_accepted, :tenant_suspended]
      assert Enum.uniq(reasons) == reasons
    end
  end

  describe "🔒 simultaneous accepting is arbitrated by the database (T032)" do
    setup :organization_with_member

    @tag subject: "Lagrange.Accounts/eight-concurrent-accepts-produce-exactly"
    test "eight concurrent accepts produce exactly one success", ctx do
      invitation = invite(ctx)

      results =
        1..8
        |> Task.async_stream(
          fn _n -> Accounts.accept_invitation(invitation, actor: ctx.invitee) end,
          timeout: :infinity,
          max_concurrency: 8
        )
        |> Enum.map(fn {:ok, result} -> result end)

      successes = Enum.filter(results, &match?({:ok, _}, &1))
      refusals = Enum.filter(results, &match?({:error, _}, &1))

      assert length(successes) == 1,
             """
             #{length(successes)} of 8 simultaneous accepts succeeded.

             ⚠️ This is the assertion the requirement rests on, and the
             membership count below cannot replace it: `Membership`'s `:grant`
             upserts on `(user_id, tenant_id)`, so two winners still leave one
             row. Only the number of successful accepts tells an arbitrated
             implementation apart from one with no arbitration at all.

             Contract *Race*: "the arbiter is the database ... not an
             application-level check-then-act."
             """

      assert length(refusals) == 7

      for {:error, error} <- refusals do
        assert Invitation.refusal(error) == :already_accepted,
               """
               The loser of a race and somebody clicking a used link a day
               later are in the same position and must be told the same thing.
               A raw `Ash.Error.Changes.StaleRecord` here is a true statement
               about a row and a useless one to a person.

               Got: #{inspect(error)}
               """
      end

      assert [_one] = memberships_of(ctx.invitee, ctx.tenant)

      reloaded = Ash.get!(Invitation, invitation.id, authorize?: false)
      assert reloaded.accepted_at
    end

    @tag subject: "Lagrange.Accounts/serial-baseline-reaches-same-outcome"
    test "🔒 a serial baseline reaches the same outcome", ctx do
      # The control. If this fails, the defect is in `:accept` itself rather
      # than in its behaviour under contention, and the test above would be
      # reporting the wrong cause.
      #
      # It also carries its own weight: the same `invitation` struct — with
      # `accepted_at` still `nil` in memory — is passed to all eight calls, so
      # this fails against any implementation whose single-use check reads the
      # struct it was handed. Measured: plant A above.
      invitation = invite(ctx)

      results =
        Enum.map(1..8, fn _n -> Accounts.accept_invitation(invitation, actor: ctx.invitee) end)

      assert length(Enum.filter(results, &match?({:ok, _}, &1))) == 1
      assert [_one] = memberships_of(ctx.invitee, ctx.tenant)
    end
  end

  describe "the audit record (T013b, FR-017, SC-007)" do
    setup :organization_with_member

    @tag subject: "Lagrange.Accounts/issuing-names-actor-organization-time"
    test "issuing names the actor, the organization and the time", ctx do
      invitation = invite(ctx)

      assert [event] = events_for(invitation.id)

      assert event.action == :invite
      assert event.action_type == :create
      assert event.resource == Invitation
      assert event.actor_user_id == ctx.inviter.id
      assert event.metadata["tenant_id"] == ctx.tenant.id
      assert event.metadata["invited_email"] == ctx.invited_email
      assert event.occurred_at
    end

    @tag subject: "Lagrange.Accounts/accepting-names-organization-somebody-just"
    test "accepting names the organization somebody just joined", ctx do
      # ⚠️ `:accept` takes no input and changes only `accepted_at`, so
      # `ash_events` alone writes an accept event without the organization,
      # and `FR-017` would hold for issuing and not for accepting.
      invitation = invite(ctx)
      {:ok, _accepted} = Accounts.accept_invitation(invitation, actor: ctx.invitee)

      assert [accept_event] =
               invitation.id
               |> events_for()
               |> Enum.filter(&(&1.action == :accept))

      assert accept_event.action_type == :update
      assert accept_event.actor_user_id == ctx.invitee.id
      assert accept_event.occurred_at

      assert accept_event.metadata["tenant_id"] == ctx.tenant.id,
             """
             The accept event does not name the organization.

             `ash_events` builds `data` from action input and
             `changed_attributes` from changeset attributes
             (`action_wrapper_helpers.ex:69`, `:126`). `:accept` has no input,
             so adding the extension alone leaves the organization out --
             silently, and only for half of `FR-017`.

             `Lagrange.Accounts.Invitation.Changes.RecordAuditSubject` is what puts
             it there. Got: #{inspect(accept_event.metadata)}
             """
    end

    @tag subject: "Lagrange.Accounts/grant-caused-itself-audited"
    test "the grant the accept caused is itself audited", ctx do
      invitation = invite(ctx)
      {:ok, _accepted} = Accounts.accept_invitation(invitation, actor: ctx.invitee)

      [membership] = memberships_of(ctx.invitee, ctx.tenant)

      assert [grant_event] = events_for(membership.id)
      assert grant_event.action == :grant
      assert grant_event.metadata["tenant_id"] == ctx.tenant.id

      # The acceptor, not the inviter: accepting is the act that created the
      # grant, and the invitation's own event already names who issued it.
      assert grant_event.actor_user_id == ctx.invitee.id
    end
  end

  # The property: an unauthenticated read must not disclose an invitation.
  #
  # With a nil actor Ash resolves `^actor(:id)` to `false` and refuses the read
  # (`Ash.Error.Forbidden`) before the filter runs, so the policy's
  # `not is_nil(invited_by_id)` guard is defence in depth, not what makes this
  # pass. If a policy ever authorizes anonymous reads, the filter runs,
  # `invited_by_id == nil` matches the platform-issued rows, and this fails.
  describe "the read policy's null actor (fail-closed)" do
    setup :organization_with_member

    @tag subject: "Lagrange.Accounts/unauthenticated-read-see-platform-issued"
    test "an unauthenticated read cannot see platform-issued invitations", ctx do
      # `invited_by_id` is nullable and the null is a REAL state, not an
      # absence: a platform-issued invitation has no inviting user. With no
      # actor, `expr(invited_by_id == ^actor(:id))` compiles to
      # `invited_by_id IS NULL` -- which matches precisely those rows. The
      # clause written to authorize an inviter reading their own invitations
      # would hand every platform-issued invitation to a stranger.
      {:ok, platform_issued} =
        Accounts.invite(ctx.invited_email, ctx.tenant.id, %{}, authorize?: false)

      assert is_nil(platform_issued.invited_by_id),
             "this test is about invitations with no inviter; fixture no longer produces one"

      # Either fail-closed outcome is correct, and which one depends on whether
      # any policy authorizes the read at all. Today it is a refusal: with a nil
      # actor no clause matches, so Ash forbids outright rather than filtering
      # to nothing. Accepting both shapes keeps this test about the property --
      # the row is not disclosed -- rather than about which of two correct
      # mechanisms delivers it.
      case Ash.read(Invitation, actor: nil) do
        {:error, %Ash.Error.Forbidden{}} ->
          :ok

        {:ok, visible} ->
          refute Enum.any?(visible, &(&1.id == platform_issued.id)),
                 """
                 An unauthenticated read returned a platform-issued invitation.

                 `invited_by_id IS NULL` is a matching row, not a non-match, so
                 the clause written to let an inviter read their own invitations
                 hands every platform-issued one to a stranger. The read policy's
                 inviter clause must be guarded with `not is_nil(invited_by_id)`.
                 """
      end
    end

    @tag subject: "Lagrange.Accounts/invited-address-still-sees-their"
    test "the invited address still sees their own invitation", ctx do
      # The positive control. Without it the assertion above passes against a
      # policy that refuses everyone, which would be a different defect wearing
      # the same green.
      invitation = invite(ctx)

      {:ok, visible} = Ash.read(Invitation, actor: ctx.invitee)

      assert Enum.any?(visible, &(&1.id == invitation.id)),
             "the invited address can no longer read the invitation addressed to them"
    end
  end
end
