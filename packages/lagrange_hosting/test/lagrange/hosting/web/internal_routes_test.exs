defmodule Lagrange.Hosting.Web.InternalRoutesTest do
  @moduledoc "Hosting's loopback routes mount on the internal router only (`web-shell/FR-432`)."
  use Lagrange.Platform.DataCase, async: true

  import Plug.Test, only: [conn: 2]

  alias Lagrange.Hosting.Test.InternalRouter

  @tag scenario: "web-shell/FR-432/S1"
  @tag subject: "web-shell/FR-432/S1/the-tls-ask-answers-on-the-internal"
  test "the TLS ask answers on the internal router and is 404 on the public endpoint" do
    path = "/internal/tls/authorize?domain=nobody-owns-this.example.com"

    assert InternalRouter.call(conn(:get, path), InternalRouter.init([])).status == 403

    assert Lagrange.Hosting.Test.Endpoint.call(conn(:get, path), []).status == 404
  end

  @tag scenario: "web-shell/FR-432/S1"
  @tag subject: "web-shell/FR-432/S1/the-release-answers-on-the-internal"
  test "the release answers on the internal router" do
    conn = InternalRouter.call(conn(:get, "/internal/release"), InternalRouter.init([]))

    assert conn.status == 200
    assert String.ends_with?(conn.resp_body, "\n")
  end
end
