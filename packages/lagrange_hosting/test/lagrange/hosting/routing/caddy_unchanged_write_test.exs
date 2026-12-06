defmodule Lagrange.Hosting.Routing.CaddyUnchangedWriteTest do
  @moduledoc """
  `routing/FR-060/S4` on a real proxy: what Caddy hands back compares equal to
  what the client placed, so a set it already holds is not written.
  """
  # Sync: node_global -- replaces the one real Caddy's whole route set.
  use ExUnit.Case, async: false

  alias Lagrange.Hosting.Routing.CaddyClient

  @moduletag :integration_caddy

  @tag scenario: "routing/FR-060/S4/not-written-twice"
  test "an unchanged route set is not written twice" do
    routes = [
      %{hostname: "unchanged-a.test", upstream: "127.0.0.1:9"},
      %{hostname: "unchanged-b.test", upstream: "127.0.0.1:9", crawler_file: "User-agent: *\n"}
    ]

    on_exit(fn -> CaddyClient.replace_routes([]) end)
    test = self()
    opts = [platform_upstreams: ["127.0.0.1:9"], before_write: fn -> send(test, :write) end]

    assert {:ok, 2} = CaddyClient.replace_routes(routes, opts)
    assert_received :write

    assert {:ok, 2} = CaddyClient.replace_routes(routes, opts)
    refute_received :write
  end
end
