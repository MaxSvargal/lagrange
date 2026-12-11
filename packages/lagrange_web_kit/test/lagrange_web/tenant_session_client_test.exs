defmodule LagrangeWeb.TenantSessionClientTest do
  @moduledoc """
  The tenant session's bind records the client behind the trusted proxy and
  its user agent on the bound session (`accounts/FR-072`).
  """
  # protects: accounts/FR-072 -- a session recorded with the proxy's address instead of the client's
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  alias AshAuthentication.{Info, Strategy}
  alias Lagrange.Accounts.{BoundSession, BoundSessions, User}
  alias Lagrange.Platform.TestSupport.Generators

  @tag scenario: "accounts/FR-072/S1"
  test "a bind behind the trusted proxy records the client's address and user agent" do
    tenant = Generators.Tenancy.active_tenant()
    {user, password} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(user, tenant)

    {:ok, signed_in} =
      Strategy.action(Info.strategy!(User, :password), :sign_in, %{
        "email" => user.email,
        "password" => password
      })

    token = signed_in.__metadata__.token

    Plug.Test.conn(:get, "/")
    |> Map.put(:remote_ip, {127, 0, 0, 1})
    |> Plug.Conn.put_req_header("x-forwarded-for", "203.0.113.7")
    |> Plug.Conn.put_req_header("user-agent", "Firefox/140")
    |> Plug.Test.init_test_session(%{"user_token" => token})
    |> Plug.Conn.assign(:current_user, user)
    |> LagrangeWeb.TenantSession.bind(tenant.id)

    {:ok, jti} = BoundSessions.jti(token)

    session =
      BoundSession
      |> Ash.Query.for_read(:by_jti, %{jti: jti}, Lagrange.Scope.system_opts(tenant.id))
      |> Ash.read_one!()

    assert session.client_address == "203.0.113.7"
    assert session.user_agent == "Firefox/140"
  end
end
