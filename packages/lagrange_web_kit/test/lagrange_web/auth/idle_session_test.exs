defmodule LagrangeWeb.Auth.IdleSessionTest do
  @moduledoc "A bound session ends after its organization's idle limit (`accounts/FR-062`)."
  # protects: accounts/FR-062 -- a session kept alive past the organization's idle limit, or by a heartbeat
  # Sync: named_process -- the sign-in throttle's counter is one named table.
  use Lagrange.Platform.DataCase, async: false

  @moduletag :capture_log

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import LagrangeTestKit.Config, only: [with_config: 2]
  import LagrangeTestKit.Events, only: [listen: 1, assert_event: 2]

  alias AshAuthentication.{Info, Strategy}
  alias AshAuthentication.Plug.Helpers
  alias Lagrange.Accounts.{BoundSession, BoundSessions, User}
  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.Live.SessionHook
  alias LagrangeWeb.Plugs.BindOrganization

  @endpoint LagrangeWebKit.TestEndpoint
  @page "/projects/42?tab=notes"

  setup_all do
    Authority.start()
  end

  setup do
    with_config(:lagrange_kernel, product: AuthorityProduct)
    start_supervised!({LagrangeWeb.Auth.Throttle.Counter, clean_period: :timer.minutes(1)})

    tenant = Generators.Tenancy.active_tenant()
    {member, password} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(member, tenant)
    Authority.sign_in(tenant.id, :idle_after, Duration.new!(minute: 15))

    {:ok, signed_in} =
      Strategy.action(Info.strategy!(User, :password), :sign_in, %{
        "email" => member.email,
        "password" => password
      })

    %{tenant: tenant, member: member, password: password, token: signed_in.__metadata__.token}
  end

  defp request(ctx) do
    build_conn(:get, @page)
    |> Plug.Test.init_test_session(%{"user_token" => ctx.token, "tenant_id" => ctx.tenant.id})
    |> Plug.Conn.assign(:current_user, ctx.member)
    |> BindOrganization.call([])
  end

  # The person's last recorded request, `minutes` ago.
  defp idle_for(ctx, minutes) do
    {:ok, jti} = BoundSessions.jti(ctx.token)

    BoundSession
    |> Ash.Query.for_read(:by_jti, %{jti: jti}, Lagrange.Scope.system_opts(ctx.tenant.id))
    |> Ash.read_one!()
    |> Ash.Seed.update!(%{last_request_at: DateTime.add(DateTime.utc_now(), -minutes, :minute)})
  end

  defp signs_in?(token) do
    match?(
      {:ok, _},
      Helpers.authenticate_resource_from_session(User, %{"user_token" => token}, User, [])
    )
  end

  @tag scenario: "accounts/FR-062/S1"
  test "an idle session ends and returns after sign-in", ctx do
    assert %{halted: false} = request(ctx)

    idle_for(ctx, 16)
    conn = request(ctx)

    assert conn.halted
    assert redirected_to(conn) =~ "sign-in"
    assert Plug.Conn.get_session(conn, "user_token") == nil
    assert Plug.Conn.get_session(conn, "return_to") == @page
    assert Plug.Conn.get_session(conn, "tenant_id") == ctx.tenant.id
    refute signs_in?(ctx.token)

    signed_in =
      build_conn(:post, "/auth/user/password/sign_in", %{
        "user" => %{"email" => to_string(ctx.member.email), "password" => ctx.password}
      })
      |> Plug.Test.init_test_session(%{"return_to" => @page, "tenant_id" => ctx.tenant.id})
      |> Plug.Conn.put_private(:plug_skip_csrf_protection, true)
      |> Plug.Conn.put_private(:phoenix_endpoint, @endpoint)
      |> Map.put(:secret_key_base, @endpoint.config(:secret_key_base))
      |> LagrangeWeb.Test.Router.call(LagrangeWeb.Test.Router.init([]))

    assert redirected_to(signed_in) == @page
    assert Plug.Conn.get_session(signed_in, "tenant_id") == ctx.tenant.id
  end

  @tag subject: "LagrangeWeb.Plugs.BindOrganization/within-limit"
  test "a request inside the limit keeps the session", ctx do
    assert %{halted: false} = request(ctx)
    idle_for(ctx, 14)
    assert %{halted: false} = request(ctx)
    assert signs_in?(ctx.token)
  end

  @tag scenario: "accounts/FR-062/S2"
  test "a heartbeat does not keep a session alive", ctx do
    :ok = BoundSessions.bound(ctx.member, ctx.tenant.id, ctx.token, nil)

    {:ok, view, _html} =
      live_isolated(
        Plug.Conn.assign(build_conn(), :current_user, ctx.member),
        LagrangeWeb.Test.BoundSessionLive,
        session: %{"user_token" => ctx.token, "tenant_id" => ctx.tenant.id}
      )

    # A render is all a heartbeat-only page does; it records nothing.
    assert render(view) =~ "bound"
    idle_for(ctx, 16)
    send(view.pid, {SessionHook, :idle_due})

    assert_redirect(view)
    refute signs_in?(ctx.token)
  end

  @tag subject: "LagrangeWeb.Live.SessionHook/event-counts"
  test "an event the person sends keeps the session", ctx do
    :ok = BoundSessions.bound(ctx.member, ctx.tenant.id, ctx.token, nil)

    {:ok, view, _html} =
      live_isolated(
        Plug.Conn.assign(build_conn(), :current_user, ctx.member),
        LagrangeWeb.Test.BoundSessionLive,
        session: %{"user_token" => ctx.token, "tenant_id" => ctx.tenant.id}
      )

    idle_for(ctx, 14)
    tenant_id = ctx.tenant.id
    listen([:lagrange, :accounts, :binding, :seen])
    render_click(view, "touch", %{})
    assert_event([:lagrange, :accounts, :binding, :seen], %{tenant_id: ^tenant_id})
    send(view.pid, {SessionHook, :idle_due})

    assert render(view) =~ "bound"
    assert signs_in?(ctx.token)

    # Two minutes on, the limit counts from the event, not from 14 minutes ago.
    later = DateTime.add(DateTime.utc_now(), 2, :minute)
    assert {:ok, %DateTime{}} = BoundSessions.due(ctx.tenant.id, ctx.token, later)
  end
end
