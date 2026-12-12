defmodule LagrangeWeb.Live.PasswordLiveTest do
  @moduledoc "A signed-in person changes their password in place (`web-shell/FR-424`)."
  # protects: web-shell/FR-424 -- an organization's password demand sending the person to the reset mail or out of the organization
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias AshAuthentication.{Info, Strategy}
  alias Lagrange.Accounts.User
  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.Plugs.BindOrganization

  @endpoint LagrangeWebKit.TestEndpoint

  @ten "ten chars!"
  @eleven "eleven char"
  @fourteen "fourteen chars"

  setup_all do
    Authority.start()
  end

  setup do
    with_config(:lagrange_kernel, product: AuthorityProduct)

    tenant = Generators.Tenancy.active_tenant()
    {member, @ten} = Generators.Accounts.confirmed_user(password: @ten)
    Generators.Accounts.membership(member, tenant)

    Authority.sign_in(tenant.id, :judge_password, 12)
    {:ok, member} = sign_in(member, @ten)

    %{tenant: tenant.id, member: member}
  end

  defp sign_in(member, password) do
    Strategy.action(Info.strategy!(User, :password), :sign_in, %{
      "email" => to_string(member.email),
      "password" => password
    })
  end

  defp page_of_o(member, tenant_id) do
    build_conn(:get, "/projects")
    |> Plug.Test.init_test_session(%{"tenant_id" => tenant_id})
    |> Plug.Conn.assign(:current_user, member)
    |> BindOrganization.call([])
  end

  defp password_page(member, return_to) do
    build_conn()
    |> Plug.Test.init_test_session(%{"return_to" => return_to})
    |> AshAuthentication.Plug.Helpers.store_in_session(member)
    |> live("/account/password")
  end

  defp submit(view, password) do
    view
    |> form("#password-form",
      password: %{
        current_password: @ten,
        password: password,
        password_confirmation: password
      }
    )
    |> render_submit()
  end

  @tag scenario: "web-shell/FR-424/S1"
  test "an organization asking for a new password gets one in place, then its page", ctx do
    conn = page_of_o(ctx.member, ctx.tenant)
    assert conn.halted
    assert redirected_to(conn) == "/account/password"
    assert Plug.Conn.get_session(conn, :return_to) == "/projects"

    {:ok, view, html} = password_page(ctx.member, "/projects")
    assert html =~ ~s(href="/?identity=reset") or html =~ ~s(href="/reset")

    submit(view, @fourteen)
    assert_redirect(view, "/projects")

    assert %{halted: false} = page_of_o(ctx.member, ctx.tenant)
    assert {:ok, %User{}} = sign_in(ctx.member, @fourteen)
  end

  @tag scenario: "web-shell/FR-424/S2"
  test "a password the organization's rules refuse shows their message and changes nothing",
       ctx do
    {:ok, view, _html} = password_page(ctx.member, "/projects")

    html = submit(view, @eleven)
    assert html =~ "must be at least 12 characters in this organization"
    assert has_element?(view, ~s([data-error-for="password"]))

    assert {:ok, %User{}} = sign_in(ctx.member, @ten)
    assert {:error, _refused} = sign_in(ctx.member, @eleven)
    assert render(view) =~ "Set a new password"
    assert page_of_o(ctx.member, ctx.tenant).halted
  end
end
