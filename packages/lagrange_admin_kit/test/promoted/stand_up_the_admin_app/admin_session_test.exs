defmodule Lagrange.Promoted.StandUpTheAdminApp.AdminSessionTest do
  @moduledoc """
  `operators/FR-001/S2` -- a customer session is signed out on the admin
  origin. `operators/FR-002/S3` -- disabling an operator ends their open
  sessions. `admin-console/FR-002/S1` -- with the password flag off, a crafted
  sign-in creates no session. `admin-console/FR-002/S2` -- a session lasts
  3 days: idle for longer, it is sent to sign-in.

  S2 moves the clock by writing the session's `last_active_at` (unix seconds),
  the key `LagrangeAdminWeb.Plugs.IdleTimeout` reads, beside the library's real
  token. A fresh value is graded beside it, so a plug that sends every session
  to sign-in does not pass.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest
  import LagrangeAdminWeb.OperatorFixtures

  alias Lagrange.Platform.TestSupport.Generators

  defp password_auth(on?), do: with_config(:lagrange_platform, operator_password_auth?: on?)

  defp sign_in_post(conn, email, offset \\ 0) do
    dispatch(conn, @endpoint, :post, "/auth/operator/password/sign_in", %{
      "operator" => %{
        "email" => to_string(email),
        "password" => password(),
        "totp_code" => code(email, offset)
      }
    })
  end

  defp sign_in_action(email, offset) do
    strategy = AshAuthentication.Info.strategy!(Lagrange.Operators.Operator, :password)

    AshAuthentication.Strategy.action(strategy, :sign_in, %{
      "email" => to_string(email),
      "password" => password(),
      "totp_code" => code(email, offset)
    })
  end

  defp with_session(conn, subject, extra \\ %{}) do
    conn
    |> Plug.Test.init_test_session(extra)
    |> AshAuthentication.Plug.Helpers.store_in_session(subject)
  end

  defp sent_to_sign_in?(%Plug.Conn{status: status} = conn) when status in [302, 303],
    do: conn |> redirected_to(status) |> String.contains?("sign-in")

  defp sent_to_sign_in?(_conn), do: false

  describe "operators/FR-001/S2" do
    @tag subject: "LagrangeAdminWeb.SessionController/a-valid-customer-session-is-signed-out"
    test "a valid customer session is signed out on the admin origin", %{conn: conn} do
      email = "operator-#{System.unique_integer([:positive])}@example.test"
      {user, _password} = Generators.Accounts.confirmed_user(email: email)
      enrolled_operator(email)

      conn = conn |> with_session(user) |> get("/")
      assert sent_to_sign_in?(conn)
    end
  end

  describe "operators/FR-002/S3" do
    @tag subject: "LagrangeAdminWeb.OperatorLive/a-disabled-operator-s-live-page-closes"
    test "a disabled operator's live page closes and the next request signs in", %{conn: conn} do
      operator = enrolled_operator()

      signed_in = sign_in_post(conn, operator.email)
      assert signed_in.status in [302, 303]
      conn = recycle(signed_in)

      assert {:ok, view, _html} = live(conn, "/operators")
      ref = Process.monitor(view.pid)

      {:ok, _line} = Lagrange.Operators.Commands.disable(to_string(operator.email))

      assert_receive {:DOWN, ^ref, :process, _pid, _reason}, 2_000
      assert conn |> get("/") |> sent_to_sign_in?()
    end
  end

  describe "admin-console/FR-002/S1" do
    @tag subject: "LagrangeAdminWeb.SessionController/with-the-flag-off-a-crafted-password"
    test "with the flag off a crafted password sign-in creates no session", %{conn: conn} do
      operator = enrolled_operator()
      password_auth(false)

      posted = sign_in_post(conn, operator.email)
      assert {:error, _} = sign_in_action(operator.email, 1)

      assert posted |> recycle() |> get("/") |> sent_to_sign_in?()
    end

    @tag subject: "LagrangeAdminWeb.SessionController/with-the-flag-off-the-sign-in"
    test "with the flag off the sign-in page offers no password form", %{conn: conn} do
      password_auth(false)
      html = conn |> get("/sign-in") |> html_response(200)
      refute html =~ ~s|type="password"|
    end
  end

  describe "admin-console/FR-002/S2" do
    setup do
      operator = enrolled_operator()
      {:ok, signed_in} = sign_in_action(operator.email, 0)
      %{operator: signed_in}
    end

    @tag subject: "LagrangeAdminWeb.SessionController/3-days-and-a-minute-idle-is"
    test "3 days and a minute idle is sent to sign-in", %{conn: conn, operator: operator} do
      stale = System.os_time(:second) - (3 * 24 * 60 + 1) * 60
      conn = conn |> with_session(operator, %{"last_active_at" => stale}) |> get("/")
      assert sent_to_sign_in?(conn)
    end

    @tag subject: "LagrangeAdminWeb.SessionController/2-days-idle-still-reaches-the-page"
    test "2 days idle still reaches the page", %{conn: conn, operator: operator} do
      fresh = System.os_time(:second) - 2 * 24 * 60 * 60
      conn = conn |> with_session(operator, %{"last_active_at" => fresh}) |> get("/")
      assert conn.status == 200
    end

    @tag subject: "LagrangeAdminWeb.SessionController/the-session-s-token-lives-at-most"
    test "the session's token lives at most 30 days", %{operator: operator} do
      {:ok, %{"exp" => exp, "iat" => iat}} = Joken.peek_claims(operator.__metadata__.token)
      assert exp - iat <= 30 * 24 * 60 * 60
    end
  end
end
