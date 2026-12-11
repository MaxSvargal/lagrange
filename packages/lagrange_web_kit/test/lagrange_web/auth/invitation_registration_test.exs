defmodule LagrangeWeb.Auth.InvitationRegistrationTest do
  @moduledoc """
  The registration form names the invitation the person came from, so the
  inviting organization judges the password (`accounts/FR-071`).
  """
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Invitation
  alias Lagrange.Accounts.User
  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators

  @endpoint LagrangeWebKit.TestEndpoint

  setup_all do
    Authority.start()
  end

  setup do
    with_config(:lagrange_kernel, product: AuthorityProduct)

    o = Generators.Tenancy.active_tenant()
    {inviter, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(inviter, o)
    Authority.sign_in(o.id, :judge_password, 12)

    email = "x-#{System.unique_integer([:positive])}@example.com"

    invitation =
      Invitation
      |> Ash.Changeset.for_create(:invite, %{email: email, tenant_id: o.id}, actor: inviter)
      |> Ash.create!()

    %{email: email, invitation: invitation}
  end

  @tag subject: "LagrangeWeb.Auth.IdentityForm/registration-names-the-invitation"
  test "a registration from an invitation link is judged by the inviting organization", ctx do
    session = %{"return_to" => "/invitations/#{ctx.invitation.id}"}

    {:ok, view, _html} =
      live_isolated(build_conn(), LagrangeWebKit.RegisterLive, session: session)

    html =
      view
      |> form("#register", %{
        "user" => %{
          "email" => ctx.email,
          "password" => "nine char",
          "password_confirmation" => "nine char"
        }
      })
      |> render_submit()

    assert html =~ "at least 12 characters"

    assert [_error] =
             html
             |> LazyHTML.from_fragment()
             |> LazyHTML.query("#register_password-error")
             |> Enum.to_list()

    refute match?({:ok, %User{}}, Accounts.get_user_by_email(ctx.email, authorize?: false))
  end
end
