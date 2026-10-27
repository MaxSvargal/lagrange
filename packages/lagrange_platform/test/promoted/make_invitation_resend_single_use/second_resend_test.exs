Code.require_file(
  "../manage_tenants_from_the_admin/support/tenants.exs",
  __DIR__
)

defmodule Lagrange.Promoted.MakeInvitationResendSingleUse.SecondResendTest do
  @moduledoc """
  Promoted out of the archived change make-invitation-resend-single-use.

  `accounts/FR-035/S1` -- a second resend from a stale copy is refused.
  `accounts/FR-035/S2` -- two resends at once make one replacement.

  The admin view holds the invitation as it read it, so "a stale copy" is the
  struct read before the first resend. The sandbox serialises the two
  tasks of S2, so S2 pins the outcome; the row lock that decides a true
  overlap is the one `ArbitrateSingleUse` already relies on.
  """
  # Sync: app_env -- flips the node-global operator password flag.
  use Lagrange.Platform.DataCase, async: false
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Invitation
  alias Lagrange.Promoted.ManageTenantsFromTheAdmin.ManageTenants.Support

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

  defp pending(tenant), do: Accounts.outstanding_invitations_in!(tenant.id, authorize?: false)

  defp mails(email) do
    [worker: Lagrange.Accounts.IdentityMail]
    |> all_enqueued()
    |> Enum.count(&(inspect(&1.args) =~ email))
  end

  describe "accounts/FR-035/S1" do
    @tag subject: "Lagrange.Accounts.Invitation/second-resend-from-stale-copy"
    test "a second resend from a stale copy is refused and changes nothing", ctx do
      assert {:ok, replaced} = resend(ctx.invitation, ctx.operator)
      mailed = mails(ctx.email)

      assert {:error, error} = resend(ctx.invitation, ctx.operator)
      assert Invitation.refusal(error) == :superseded

      assert [only] = pending(ctx.tenant)
      assert only.id == replaced.superseded_by_id
      assert mails(ctx.email) == mailed

      reread = Ash.get!(Invitation, ctx.invitation.id, authorize?: false)
      assert reread.superseded_by_id == replaced.superseded_by_id
    end
  end

  describe "accounts/FR-035/S2" do
    @tag subject: "Lagrange.Accounts.Invitation/two-resends-at-once-make"
    test "two resends at once make one replacement and one refusal", ctx do
      results =
        [ctx.invitation, ctx.invitation]
        |> Enum.map(fn invitation -> Task.async(fn -> resend(invitation, ctx.operator) end) end)
        |> Task.await_many(30_000)

      assert [{:ok, replaced}] = Enum.filter(results, &match?({:ok, _}, &1))
      assert [{:error, error}] = Enum.filter(results, &match?({:error, _}, &1))
      assert Invitation.refusal(error) == :superseded

      assert [only] = pending(ctx.tenant)
      assert only.id == replaced.superseded_by_id
    end
  end
end
