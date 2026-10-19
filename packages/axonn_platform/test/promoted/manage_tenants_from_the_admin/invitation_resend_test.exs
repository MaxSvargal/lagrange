# Promoted on 2026-10-01 from the archived change's contract grader
# openspec/changes/archive/2026-10-01-manage-tenants-from-the-admin/contract/invitation_resend_test.exs.
# A scenario test stops running the day its change is archived, so the
# file itself is the promotion target.

Code.require_file("support/tenants.exs", __DIR__)

defmodule Axonn.Promoted.ManageTenantsFromTheAdmin.ManageTenants.InvitationResendTest do
  @moduledoc """
  `accounts/FR-023/S1` -- an operator resends a pending invitation; the
  original link is refused and the new one is accepted. Only a pending
  invitation can be resent.

  The invitation's id is its link, so "the original link" is the
  original row, accepted by the invited account as the admin would.
  """
  # Sync: flips the node-global operator password flag.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Accounts
  alias Axonn.Accounts.Invitation
  alias Axonn.Platform.TestSupport.Generators
  alias Axonn.Promoted.ManageTenantsFromTheAdmin.ManageTenants.Support

  setup {Support, :operator_auth}

  @reason %{operator_reason: "the invitee lost the mail"}

  @moduletag given: [:tenant]
  setup %{tenant: tenant} do
    email = "invitee-#{System.unique_integer([:positive])}@example.test"
    invitation = Accounts.invite!(email, tenant.id, authorize?: false)
    %{email: email, invitation: invitation, operator: Support.operator!()}
  end

  defp resend(invitation, operator),
    do: Accounts.resend_invitation(invitation, actor: operator, context: @reason)

  defp accept(invitation, user), do: Accounts.accept_invitation(invitation, actor: user)

  describe "accounts/FR-023/S1" do
    @tag subject: "Axonn.Accounts.Invitation/original-link-is-refused-and"
    test "the original link is refused and the new one is accepted", ctx do
      assert {:ok, old} = resend(ctx.invitation, ctx.operator)
      assert is_binary(old.superseded_by_id)
      new = Ash.get!(Invitation, old.superseded_by_id, authorize?: false)
      assert new.email == ctx.invitation.email
      assert new.tenant_id == ctx.tenant.id
      assert DateTime.compare(new.expires_at, DateTime.utc_now()) == :gt

      {user, _password} = Generators.Accounts.confirmed_user(email: ctx.email)

      assert {:error, error} = accept(old, user)
      assert Invitation.refusal(error) == :superseded

      assert {:ok, accepted} = accept(new, user)
      assert accepted.accepted_at
    end

    @tag subject: "Axonn.Accounts/accepted-invitation-cannot-be-resent"
    test "an accepted invitation cannot be resent", ctx do
      {user, _password} = Generators.Accounts.confirmed_user(email: ctx.email)
      {:ok, accepted} = accept(ctx.invitation, user)

      assert {:error, _} = resend(accepted, ctx.operator)
    end

    @tag subject: "Axonn.Accounts/expired-invitation-cannot-be-resent"
    test "an expired invitation cannot be resent", ctx do
      expired =
        Ash.Seed.update!(ctx.invitation, %{expires_at: DateTime.add(DateTime.utc_now(), -60)})

      assert {:error, _} = resend(expired, ctx.operator)
    end

    @tag subject: "Axonn.Accounts/superseded-invitation-cannot-be-resent"
    test "a superseded invitation cannot be resent", ctx do
      {:ok, old} = resend(ctx.invitation, ctx.operator)
      assert {:error, _} = resend(old, ctx.operator)
    end

    @tag subject: "Axonn.Accounts/resend-is-audited-with-operator"
    test "the resend is audited with the operator's reason", ctx do
      {:ok, _old} = resend(ctx.invitation, ctx.operator)

      assert [event] = Enum.filter(Support.audit_for(ctx.tenant.id), &(&1.action == "resend"))
      assert event.operator_id == ctx.operator.id
      assert event.reason == "the invitee lost the mail"
    end
  end
end
