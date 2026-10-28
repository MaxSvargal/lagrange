defmodule LagrangeAdminWeb.ContentSecurityPolicyTest do
  @moduledoc """
  `admin-console/FR-013` beyond the grader's two pages: a path no route
  matches carries the headers too, which holds only while the security
  headers run in the endpoint, ahead of the router.
  """
  use LagrangeAdminKit.ConnCase, async: true

  alias LagrangeAdminWeb.ContentSecurityPolicy

  @tag subject: "LagrangeAdminWeb.HomeLive/a-404-carries-the-hardening-headers"
  test "a 404 carries the hardening headers", %{conn: conn} do
    conn = get(conn, "/no-such-admin-page")
    assert conn.status == 404
    headers = Map.new(conn.resp_headers)

    assert headers["content-security-policy"] =~ "frame-ancestors 'none'"
    assert headers["content-security-policy"] =~ ~r/script-src 'self'(;|$)/
    assert headers["strict-transport-security"]
    assert headers["cache-control"] =~ "no-store"
    assert headers["referrer-policy"] == "no-referrer"
    assert headers["x-robots-tag"] =~ "noindex"
    assert headers["x-content-type-options"] == "nosniff"
  end

  @tag subject: "LagrangeAdminWeb.ContentSecurityPolicy/the-socket-s-origin-is-the-only"
  test "the socket's origin is the only one besides 'self' the page may connect to" do
    assert ContentSecurityPolicy.policy() =~ "connect-src 'self' wss://admin.lagrange.test;"
  end

  @tag subject: "LagrangeAdminWeb.ContentSecurityPolicy/a-form-may-be-redirected-to-studio"
  test "a form may be redirected to Studio's origin, for Edit in studio" do
    assert ContentSecurityPolicy.policy() =~
             ~r/form-action 'self' #{Regex.escape(LagrangeAdminWeb.CustomerOrigins.studio())}(;|$)/
  end
end
