defmodule Lagrange.Accounts.NotifyOnMembershipTest do
  @moduledoc """
    `accounts/FR-012` — an accepted invitation tells the members who asked to be
    told, and tells nobody else.

    The person who joined holds an enabled `:member_joined` preference and
    becomes a member in the transaction that would mail them, so only
    `Lagrange.Accounts.Notification.recipients/4`'s `:except` keeps them off the
    list. The switch and the membership read, which exclude everyone else, are
    graded in `notification_preference_test.exs`.

    The assertions are counts, and the mailbox is never empty to begin with
    (confirmation mails, the invitation itself), so it is drained by hand before
    the act: `assert_email_sent/1` says nothing about mails behind the one it
    takes.

    The mail is sent from an Oban job that `Oban.drain_queue/1` runs in its own
    process, so `set_swoosh_global` is needed; without it every assertion reads
    an empty mailbox and passes. Global mode forbids `async: true`.
  """
  # Sync: node_global -- stops and restarts Oban; swoosh global mode.
  use Lagrange.Platform.DataCase, async: false

  import Lagrange.Platform.TestSupport.Helpers,
    only: [flush: 0, mailbox: 0, restart_oban: 0, without_oban!: 0]

  import Swoosh.TestAssertions, only: [set_swoosh_global: 1]

  alias Lagrange.Accounts
  alias Lagrange.Platform.TestSupport.Generators

  setup :set_swoosh_global

  setup do
    tenant = Generators.Tenancy.active_tenant()
    other = Generators.Tenancy.active_tenant()

    {inviter, _password} = Generators.Accounts.user()
    {asker, _password} = Generators.Accounts.user()
    {quiet, _password} = Generators.Accounts.user()
    {switched_off, _password} = Generators.Accounts.user()
    {stranger, _password} = Generators.Accounts.user()

    for person <- [inviter, asker, quiet, switched_off],
        do: Generators.Accounts.membership(person, tenant)

    Generators.Accounts.membership(stranger, other)

    invited_email = "joins-#{System.unique_integer([:positive])}@example.test"
    {invitee, _password} = Generators.Accounts.user(email: invited_email)

    ask(asker, tenant, true)
    ask(switched_off, tenant, false)

    # The switch that must not fire: on, in this organization, held by the
    # person the mail would be about.
    ask(invitee, tenant, true)

    # And the switch in the organization next door, on, so "nobody else" is
    # asserted against somebody who did ask — just not here.
    ask(stranger, other, true)

    %{
      tenant: tenant,
      inviter: inviter,
      asker: asker,
      quiet: quiet,
      switched_off: switched_off,
      stranger: stranger,
      invitee: invitee,
      invited_email: invited_email
    }
  end

  describe "an accepted invitation mails the members who asked" do
    @describetag scenario: "accounts/FR-012/S1"

    @tag subject: "Lagrange.Accounts/one-mail-one-member-asked"
    test "one mail, to the one member who asked", ctx do
      invitation = invite(ctx)
      flush()

      {:ok, _accepted} = Accounts.accept_invitation(invitation, actor: ctx.invitee)
      drain()

      assert [email] = mailbox()
      assert email.to == [{"", to_string(ctx.asker.email)}]

      # Named preference and a link to the surface holding it, which
      # `accounts/FR-012` states in the same breath as the recipients.
      assert email.html_body =~ "Someone joins"
      assert email.html_body =~ "section=organization-notifications"

      # The organization's own addresses name no organization,
      # because the session is bound to one already. A `tenant=` in this link
      # would be the identifier that requirement forbids.
      refute email.html_body =~ ctx.tenant.id

      assert email.subject =~ ctx.invited_email
    end

    @tag subject: "Lagrange.Accounts/nobody-else-mailed-including-person"
    test "nobody else is mailed, including the person who joined", ctx do
      invitation = invite(ctx)
      flush()

      {:ok, _accepted} = Accounts.accept_invitation(invitation, actor: ctx.invitee)
      drain()

      recipients = mailbox() |> Enum.flat_map(& &1.to) |> Enum.map(fn {_name, to} -> to end)

      assert recipients == [to_string(ctx.asker.email)]

      for {who, person} <- [
            quiet: ctx.quiet,
            switched_off: ctx.switched_off,
            stranger: ctx.stranger,
            invitee: ctx.invitee
          ] do
        refute to_string(person.email) in recipients,
               "#{who} was mailed about a membership. " <>
                 "accounts/FR-012 mails the members who asked and nobody else; the " <>
                 "invitee holds an enabled switch here, so their exclusion is " <>
                 "recipients/4's :except rather than an accident."
      end
    end

    @tag subject: "Lagrange.Accounts/new-member-member-exclusion-unfinished"
    test "the new member is a member, so the exclusion is not an unfinished grant", ctx do
      invitation = invite(ctx)
      flush()

      {:ok, _accepted} = Accounts.accept_invitation(invitation, actor: ctx.invitee)

      assert {:ok, _membership} =
               Accounts.membership_for(ctx.invitee.id, ctx.tenant.id, authorize?: false)

      # And they would be a recipient of the next arrival, which is what makes
      # the refutation above about `:except` and not about the membership read.
      assert ctx.tenant.id
             |> Lagrange.Accounts.Notification.recipients(:member_joined, nil)
             |> Enum.map(& &1.id)
             |> Enum.sort() == Enum.sort([ctx.asker.id, ctx.invitee.id])
    end

    @tag subject: "Lagrange.Accounts/enqueue-refused-leaves-membership-granted"
    test "an enqueue that is refused leaves the membership granted", ctx do
      invitation = invite(ctx)
      flush()

      without_oban!()

      # The Elixir-level refusal, for the reason
      # `apps/axonn/test/axonn/engine/notify_on_run_failure_test.exs` records in full: with no Oban
      # instance running `Oban.insert/1` raises before it opens a statement, so
      # the accept's transaction is untouched and the swallow in
      # `Lagrange.Accounts.Invitation.Changes.GrantMembership` is what decides the
      # outcome. `accounts/FR-012`'s "sending MUST NOT be able to undo the
      # membership" is this assertion.
      assert {:ok, _accepted} = Accounts.accept_invitation(invitation, actor: ctx.invitee)

      assert {:ok, _membership} =
               Accounts.membership_for(ctx.invitee.id, ctx.tenant.id, authorize?: false)

      with_oban!()

      refute queued?(),
             "a job exists, so the enqueue was not actually refused and this test " <>
               "proves nothing about a refusal."

      drain()
      assert mailbox() == []
    end
  end

  describe "a refused second accept" do
    @describetag scenario: "accounts/FR-012/S2"

    test "sends no second mail", ctx do
      invitation = invite(ctx)
      flush()

      {:ok, accepted} = Accounts.accept_invitation(invitation, actor: ctx.invitee)
      drain()
      assert [_first] = mailbox()

      # `ArbitrateSingleUse` refuses this, and `accounts/FR-012` takes that
      # guarantee rather than adding a uniqueness rule to the worker — which is
      # why `Lagrange.Accounts.Workers.NotifyMembershipWorker` declares none, and why this
      # is the test that fails if the arbiter is ever relaxed.
      assert {:error, _refused} = Accounts.accept_invitation(accepted, actor: ctx.invitee)
      drain()

      assert mailbox() == [], "a refused second accept produced a second mail."
    end
  end

  # --- the invitation --------------------------------------------------------

  defp invite(ctx) do
    Accounts.invite!(ctx.invited_email, ctx.tenant.id, %{}, actor: ctx.inviter)
  end

  # --- the mailbox -----------------------------------------------------------

  # --- the queue -------------------------------------------------------------

  defp drain, do: Oban.drain_queue(queue: :notifications, with_scheduled: true)

  defp queued? do
    Lagrange.Platform.TestRepo.exists?(
      from(job in Oban.Job,
        where: job.queue == "notifications" and job.state in ["available", "scheduled"]
      )
    )
  end

  defp with_oban!, do: restart_oban()

  # --- preferences -----------------------------------------------------------

  defp ask(person, tenant, enabled?) do
    {:ok, preference} =
      Accounts.set_notification_preference(
        %{
          user_id: person.id,
          tenant_id: tenant.id,
          subject: :member_joined,
          enabled: enabled?
        },
        actor: person
      )

    preference
  end
end
