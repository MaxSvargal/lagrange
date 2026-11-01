defmodule LagrangeWeb.RouterOptionsSignInTest do
  @moduledoc "A sign-in through a product's layouts and overrides (`web-shell/FR-411`)."
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Lagrange.Platform.TestSupport.Generators.Accounts

  @endpoint LagrangeAdminKit.Test.ProductEndpoint

  setup_all do
    start_supervised!(@endpoint)
    start_supervised!({LagrangeWeb.Auth.Throttle.Counter, clean_period: :timer.minutes(1)})
    :ok
  end

  defp sign_in(conn, email, password) do
    {:ok, view, _html} = live(conn, "/sign-in")

    view
    |> form("#user-password-sign-in-with-password", user: %{email: email, password: password})
    |> render_submit()

    view
  end

  @tag scenario: "web-shell/FR-411/S1"
  test "the sign-in page renders in the product's layouts and overrides", %{conn: conn} do
    page = conn |> get("/sign-in") |> html_response(200)

    assert page =~ ~s(data-layout="product-root")
    assert page =~ ~s(data-layout="product-auth")
    assert page =~ "product-sign-in"
  end

  @tag scenario: "web-shell/FR-411/S1"
  test "a person signs in through it", %{conn: conn} do
    {user, password} = Accounts.confirmed_user()

    {path, _flash} = conn |> sign_in(to_string(user.email), password) |> assert_redirect()
    conn = get(conn, path)
    assert redirected_to(conn) == "/"

    conn = conn |> recycle() |> get("/organizations")
    assert conn.assigns.current_user.id == user.id
    refute redirected_to(conn) == "/sign-in"
  end

  @tag scenario: "web-shell/FR-411/S1"
  test "a wrong password comes back to the page, in the product's layout", %{conn: conn} do
    {user, _password} = Accounts.confirmed_user()

    conn =
      post(conn, "/auth/user/password/sign_in", %{
        "user" => %{"email" => to_string(user.email), "password" => "not-the-password"}
      })

    assert redirected_to(conn) == "/sign-in"

    page = conn |> recycle() |> get("/sign-in") |> html_response(200)
    assert page =~ ~s(data-layout="product-auth")
    assert page =~ Phoenix.Flash.get(conn.assigns.flash, :error)
  end

  @tag scenario: "web-shell/FR-411/S1"
  test "a registration waits at the sign-in page, saying where the link went", %{conn: conn} do
    email = "new-#{System.unique_integer([:positive])}@example.test"
    password = "correct-horse-battery-staple"

    conn =
      post(conn, "/auth/user/password/register", %{
        "user" => %{"email" => email, "password" => password, "password_confirmation" => password}
      })

    assert redirected_to(conn) == "/sign-in"
    assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ email
  end

  @tag scenario: "web-shell/FR-411/S1"
  test "a page that asks for a person sends them to the sign-in page", %{conn: conn} do
    assert conn |> get("/organizations") |> redirected_to() == "/sign-in"
  end
end
