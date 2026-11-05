defmodule Lagrange.Accounts.InvitationResendEffectTest do
  @moduledoc """
  `platform/FR-021` -- a resend mails the replacement through its
  `send_invitation` effect, and a rolled-back resend records none.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Invitation
  alias Lagrange.Operators
  alias Lagrange.Operators.Totp
  alias Lagrange.Resource.Effects.Testing
  alias Lagrange.Platform.TestSupport.Generators

  @reason %{operator_reason: "the invitee lost the mail"}

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, operator_password_auth?: true)
    tenant = Generators.Tenancy.active_tenant()
    email = "resent-#{System.unique_integer([:positive])}@example.test"

    %{
      tenant: tenant,
      operator: operator!(),
      invitation: Accounts.invite!(email, tenant.id, authorize?: false)
    }
  end

  @tag subject: "Lagrange.Accounts/resend-records-replacement-effect"
  test "a resend records the replacement's effect", ctx do
    {:ok, old} = Accounts.resend_invitation(ctx.invitation, actor: ctx.operator, context: @reason)

    Testing.assert_effect(:send_invitation, key: old.superseded_by_id, tenant: ctx.tenant)
  end

  @tag subject: "Lagrange.Accounts/rolled-back-resend-records-effect"
  test "a rolled-back resend records no effect", ctx do
    {:error, {:undone, replacement_id}} =
      Lagrange.Platform.TestRepo.transaction(fn ->
        {:ok, old} =
          Accounts.resend_invitation(ctx.invitation, actor: ctx.operator, context: @reason)

        Lagrange.Platform.TestRepo.rollback({:undone, old.superseded_by_id})
      end)

    assert is_nil(Ash.get!(Invitation, ctx.invitation.id, authorize?: false).superseded_by_id)
    Testing.refute_effect(:send_invitation, key: replacement_id, tenant: ctx.tenant)
  end

  defp operator! do
    email = "operator-#{System.unique_integer([:positive])}@example.test"
    {:ok, operator} = Operators.create_operator(email, authorize?: false)
    {:ok, token} = Operators.enrollment_token(operator)
    secret = Totp.new_secret()

    {:ok, operator} =
      operator
      |> Ash.Changeset.for_update(:enroll, %{
        token: token,
        password: "operator-horse-battery-staple",
        totp_secret: secret,
        totp_code: NimbleTOTP.verification_code(secret, time: System.os_time(:second))
      })
      |> Ash.update()

    operator
  end
end
