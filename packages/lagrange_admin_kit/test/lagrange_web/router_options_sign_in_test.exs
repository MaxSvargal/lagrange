defmodule LagrangeWeb.RouterOptionsSignInTest do
  @moduledoc "A sign-in through a product's layouts and overrides (`web-shell/FR-411`)."
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Lagrange.Platform.TestSupport.Generators.Accounts
  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  @endpoint LagrangeAdminKit.Test.ProductEndpoint

  @panel LagrangeAdminKit.Test.PanelEndpoint
  @expired "This link has already been used or has expired. Sign in to continue."

  @doors [
    pages: %{
      endpoint: @endpoint,
      scenario: "web-shell/FR-411/S1",
      sign_in: "/sign-in",
      flash: :error
    },
    panel: %{
      endpoint: @panel,
      scenario: "web-shell/FR-411/S3",
      sign_in: "/?identity=sign-in",
      flash: :identity_error
    }
  ]

  setup_all do
    start_supervised!(@endpoint)
    start_supervised!(@panel)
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

  @tag subject: "web-shell/FR-411/S1/the-sign-in-page-renders-in-the-product"
  test "the sign-in page renders in the product's layouts and overrides", %{conn: conn} do
    page = conn |> get("/sign-in") |> html_response(200)

    assert page =~ ~s(data-layout="product-root")
    assert page =~ ~s(data-layout="product-auth")
    assert page =~ "product-sign-in"
  end

  @tag scenario: "web-shell/FR-411/S1"

  @tag subject: "web-shell/FR-411/S1/a-person-signs-in-through-it"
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

  @tag subject: "web-shell/FR-411/S1/a-wrong-password-comes-back-to-the-page"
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

  @tag subject: "web-shell/FR-411/S1/a-registration-waits-at-the-sign-in-page"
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

  @tag subject: "web-shell/FR-411/S1/a-page-that-asks-for-a-person-sends-them"
  test "a page that asks for a person sends them to the sign-in page", %{conn: conn} do
    assert conn |> get("/organizations") |> redirected_to() == "/sign-in"
  end

  defp refused_sign_in(endpoint, email, attempts \\ 12)

  defp refused_sign_in(_endpoint, email, 0), do: flunk("#{email} was never throttled")

  defp refused_sign_in(endpoint, email, attempts) do
    conn =
      dispatch(build_conn(), endpoint, :post, "/auth/user/password/sign_in", %{
        "user" => %{"email" => email, "password" => "not-the-password"}
      })

    if get_resp_header(conn, "retry-after") == [],
      do: refused_sign_in(endpoint, email, attempts - 1),
      else: conn
  end

  defp held(endpoint, user, password) do
    build_conn()
    |> dispatch(endpoint, :post, "/auth/user/password/sign_in", %{
      "user" => %{"email" => to_string(user.email), "password" => password}
    })
    |> recycle()
    |> dispatch(endpoint, :get, "/held")
  end

  defp sign_in_form(conn) do
    page = conn |> recycle() |> get("/sign-in") |> html_response(200)
    assert page =~ ~s(data-layout="product-auth")
    assert page =~ "user-password-sign-in-with-password"
    page
  end

  defp finished_export do
    {tenant, _scope} = Tenancy.tenant_with_scope()
    token = Base.url_encode64(:crypto.strong_rand_bytes(24), padding: false)

    Ash.Seed.seed!(Lagrange.Tenancy.ExportRun, %{
      tenant_id: tenant.id,
      trigger: :requested,
      state: :finished,
      token_hash: :sha256 |> :crypto.hash(token) |> Base.encode16(case: :lower),
      link_expires_at: DateTime.add(DateTime.utc_now(), 1, :day),
      expires_at: DateTime.add(DateTime.utc_now(), 7, :day),
      finished_at: DateTime.utc_now()
    })

    token
  end

  for {name, door} <- @doors do
    describe "under #{name}" do
      setup do
        %{door: unquote(Macro.escape(door))}
      end

      @tag scenario: door.scenario
      @tag subject: "#{door.scenario}/a-signed-out-export-link-goes-to-the-door"
      test "a signed-out export link goes to the door and comes back", %{door: door} do
        token = finished_export()

        conn = dispatch(build_conn(), door.endpoint, :get, "/exports/#{token}")

        assert redirected_to(conn) == door.sign_in
        assert get_session(conn, :return_to) == "/exports/#{token}"
      end

      @tag scenario: door.scenario
      test "the throttle sends a refused sign-in back with how long to wait", %{door: door} do
        {user, _password} = Accounts.confirmed_user()

        conn = refused_sign_in(door.endpoint, to_string(user.email))

        assert redirected_to(conn) == door.sign_in
        message = Phoenix.Flash.get(conn.assigns.flash, door.flash)
        assert message =~ "Too many attempts. Try again in"

        if door.flash == :error, do: assert(sign_in_form(conn) =~ message)
      end

      @tag scenario: door.scenario
      test "a confirm link that fails says so at the door", %{conn: conn, door: door} do
        conn =
          dispatch(conn, door.endpoint, :post, "/auth/user/confirm_new_user", %{
            "confirm" => "not-a-token"
          })

        assert redirected_to(conn) == door.sign_in
        assert Phoenix.Flash.get(conn.assigns.flash, door.flash) == @expired

        if door.flash == :error, do: assert(sign_in_form(conn) =~ @expired)
      end

      @tag scenario: door.scenario
      test "a revoked sign-in leaves an open view for the door, with no message", %{
        conn: conn,
        door: door
      } do
        {user, password} = Accounts.confirmed_user()
        {:ok, view, _html} = door.endpoint |> held(user, password) |> live()

        assert {:ok, _locked} = Lagrange.Accounts.lock_sign_in(user, "test", authorize?: false)

        assert {to, flash} = assert_redirect(view)
        assert to == door.sign_in
        assert flash == %{}

        if door.flash == :error,
          do: assert(sign_in_form(conn) =~ ~r{<p data-flash="error">\s*</p>})
      end

      @tag scenario: door.scenario
      test "an anonymous visit to a held view goes to the door", %{conn: conn, door: door} do
        assert {:error, {:redirect, %{to: to}}} =
                 conn |> dispatch(door.endpoint, :get, "/held") |> live()

        assert to == door.sign_in
      end
    end
  end
end
