defmodule Lagrange.Hosting.Routing.UpstreamFailedHeaderTest do
  @moduledoc """
  The edge route marks a failed upstream with the platform's header, and the
  cold-start page reads the old one a route placed before the rename still
  sets (`platform/FR-274/S5`).
  """
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Routing.CaddyClient

  @tag subject: "platform/FR-274/S5"
  test "a failed upstream is marked X-Lagrange-Upstream-Failed" do
    placed =
      CaddyClient.place(%{}, [%{hostname: "a.example.com", upstream: "10.0.0.1:4000"}],
        platform_upstreams: ["127.0.0.1:4000"]
      )

    [%{"handle" => [proxy]}] = placed["errors"]["routes"]

    assert Map.keys(proxy["headers"]["request"]["set"]) == ["X-Lagrange-Upstream-Failed"]
    assert CaddyClient.failed_header() == "x-lagrange-upstream-failed"
    assert "x-axonn-upstream-failed" in CaddyClient.failed_headers()
  end
end
