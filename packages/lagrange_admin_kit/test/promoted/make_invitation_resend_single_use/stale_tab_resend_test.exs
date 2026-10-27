defmodule LagrangeAdmin.Promoted.MakeInvitationResendSingleUse.StaleTabResendTest do
  @moduledoc """
  Promoted out of the archived change make-invitation-resend-single-use.

  `accounts/FR-035/S3` -- a resend from a tab that still shows the
  invitation as pending is refused in words, and the page shows the
  invitations as they are.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Lagrange.Accounts

  @moduletag given: [:operator]
  @moduletag signed_in: :operator

  defp resend_from(view, invitation) do
    view |> element("#resend-#{invitation.id}") |> render_click()

    view
    |> form("#action-form", %{item: %{reason: "the invitee lost the mail"}})
    |> render_submit()
  end

  describe "accounts/FR-035/S3" do
    @tag subject: "LagrangeAdminWeb.TenantLive.Page/the-second-tab-is-told-the-invitation"
    @tag given: [:tenant, :operator]
    test "the second tab is told the invitation was already resent", %{tenant: tenant} = ctx do
      invitation =
        Accounts.invite!("invitee-#{System.unique_integer([:positive])}@example.test", tenant.id,
          authorize?: false
        )

      {:ok, first, _html} = live(ctx.conn, "/tenants/#{tenant.id}")
      {:ok, second, _html} = live(ctx.conn, "/tenants/#{tenant.id}")

      resend_from(first, invitation)
      assert [fresh] = Accounts.outstanding_invitations_in!(tenant.id, authorize?: false)
      refute has_element?(first, "#invitation-#{invitation.id}")
      assert has_element?(second, "#invitation-#{invitation.id}")

      html = resend_from(second, invitation)

      assert html =~ "already resent"
      assert [^fresh] = Accounts.outstanding_invitations_in!(tenant.id, authorize?: false)
      refute has_element?(second, "#invitation-#{invitation.id}")
      assert has_element?(second, "#invitation-#{fresh.id}")
    end
  end
end
