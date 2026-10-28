defmodule Lagrange.Promoted.StandUpTheAdminApp.AdminEndpointTest do
  @moduledoc """
  `admin-console/FR-001/S1`, `S2` -- a customer page is not found on the admin
  origin, and the admin live socket refuses a customer origin.
  `admin-console/FR-013/S1` -- the sign-in page and a signed-in page both
  carry the hardening headers.

  S2 asks Phoenix's own origin check with the options the admin endpoint
  mounted its live socket with, so a `check_origin` set anywhere Phoenix reads
  it is graded.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import ExUnit.CaptureLog
  import LagrangeAdminWeb.OperatorFixtures

  defp status_of(fun) do
    fun.().status
  rescue
    Phoenix.Router.NoRouteError -> 404
  end

  describe "admin-console/FR-001/S1" do
    @tag subject: "LagrangeAdminKit.Endpoint/a-customer-page-is-not-found-on"
    test "a customer page is not found on the admin origin", %{conn: conn} do
      for path <- ["/workspace/studio", "/sign-up"] do
        assert status_of(fn -> get(conn, path) end) == 404
      end
    end
  end

  describe "admin-console/FR-001/S2" do
    @tag subject: "LagrangeAdminKit.Endpoint/a-customer-origin-cannot-open-the-admin"
    test "a customer origin cannot open the admin socket; the admin origin can" do
      {_path, handler, socket_opts} =
        Enum.find(@endpoint.__sockets__(), fn {_, handler, _} ->
          handler == Phoenix.LiveView.Socket
        end)

      ws = Keyword.get(socket_opts, :websocket, [])

      check = fn origin ->
        Phoenix.ConnTest.build_conn(:get, "/live/websocket")
        |> Plug.Conn.put_req_header("origin", origin)
        |> Phoenix.Socket.Transport.check_origin(handler, @endpoint, ws, fn c -> c end)
      end

      customer = LagrangeAdminWeb.CustomerOrigins.studio()

      capture_log(fn ->
        assert check.(customer).halted, "the admin socket accepted #{customer}"
      end)

      refute check.(@endpoint.url()).halted
    end
  end

  defp assert_hardened(conn) do
    [csp] = get_resp_header(conn, "content-security-policy")
    assert csp =~ "frame-ancestors 'none'"
    assert csp =~ ~r/script-src 'self'(;|$)/

    assert [_] = get_resp_header(conn, "strict-transport-security")
    assert get_resp_header(conn, "cache-control") |> Enum.join(",") =~ "no-store"
    assert get_resp_header(conn, "referrer-policy") == ["no-referrer"]
    assert get_resp_header(conn, "x-robots-tag") |> Enum.join(",") =~ "noindex"
  end

  describe "admin-console/FR-013/S1" do
    @tag subject: "LagrangeAdminKit.Endpoint/the-sign-in-page-is-hardened"
    test "the sign-in page is hardened", %{conn: conn} do
      conn |> get("/sign-in") |> assert_hardened()
    end

    @tag subject: "LagrangeAdminKit.Endpoint/a-signed-in-page-is-hardened"
    test "a signed-in page is hardened", %{conn: conn} do
      conn = conn |> sign_in(enrolled_operator()) |> get("/operators")
      assert conn.status == 200
      assert_hardened(conn)
    end
  end
end
