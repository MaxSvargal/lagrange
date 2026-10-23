defmodule AxonnAdminWeb.Plugs.IdleTimeoutTest do
  # Sync: the idle settings are global.
  use AxonnAdminKit.ConnCase, async: false

  # guards: admin-console/FR-002

  import Phoenix.LiveViewTest
  import AxonnAdminWeb.OperatorFixtures

  alias AxonnAdminWeb.Plugs.IdleTimeout

  setup do
    :ok
  end

  @tag subject: "AxonnAdminWeb.HomeLive/an-idle-live-page-is-closed-on"
  test "an idle live page is closed on the tick and its token revoked", %{conn: conn} do
    conn = sign_in(conn, enrolled_operator())

    with_config(AxonnAdminWeb.endpoint().otp_app(), %{
      IdleTimeout => [idle_seconds: 1, tick_ms: 100]
    })

    {:ok, view, _html} = live(conn, "/")
    ref = Process.monitor(view.pid)

    assert_receive {:DOWN, ^ref, :process, _pid, _reason}, 4_000
    # Past the bound the plug would refuse the cookie anyway; restore it so the
    # redirect below is the revoked token's.
    AxonnTestKit.Config.without_config(AxonnAdminWeb.endpoint().otp_app(), [IdleTimeout])
    conn = conn |> recycle() |> get("/")
    assert redirected_to(conn) == "/sign-in"
  end

  @tag subject: "AxonnAdminWeb.HomeLive/a-page-inside-the-bound-stays-open"
  test "a page inside the bound stays open across ticks", %{conn: conn} do
    conn = sign_in(conn, enrolled_operator())

    with_config(AxonnAdminWeb.endpoint().otp_app(), %{
      IdleTimeout => [idle_seconds: 60, tick_ms: 60_000]
    })

    {:ok, view, _html} = live(conn, "/")
    send(view.pid, :check_idle)
    _ = render(view)
    assert Process.alive?(view.pid)
    assert conn |> recycle() |> get("/") |> html_response(200)
  end

  @tag subject: "AxonnAdminWeb.Plugs.IdleTimeout/idle-2-counts-a-missing-value-as"
  test "idle?/2 counts a missing value as idle" do
    now = IdleTimeout.now()
    assert IdleTimeout.idle?(nil, now)
    assert IdleTimeout.idle?(now - (3 * 24 * 60 + 1) * 60, now)
    refute IdleTimeout.idle?(now - 2 * 24 * 60 * 60, now)
  end
end
