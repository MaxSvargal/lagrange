defmodule LagrangeWebKit.SecurityHeadersTest do
  # guards: every response of an endpoint carries nosniff and its policy
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias LagrangeWebKit.CSP
  alias LagrangeWebKit.SecurityHeaders

  def policy(source), do: CSP.policy([{"default-src", ["'self'", source]}])

  defp headers(opts) do
    conn(:get, "/") |> SecurityHeaders.call(SecurityHeaders.init(opts)) |> Map.get(:resp_headers)
  end

  test "with no options a response carries nosniff and no policy" do
    assert headers([]) == [
             {"cache-control", "max-age=0, private, must-revalidate"},
             {"x-content-type-options", "nosniff"}
           ]
  end

  test "the policy is asked per request and the extra headers are set" do
    headers =
      Map.new(
        headers(
          csp: {__MODULE__, :policy, ["https://a.test"]},
          headers: [{"cache-control", "no-store"}]
        )
      )

    assert headers["content-security-policy"] == "default-src 'self' https://a.test"
    assert headers["cache-control"] == "no-store"
    assert headers["x-content-type-options"] == "nosniff"
  end

  test "an unknown option is refused at init" do
    assert_raise ArgumentError, fn -> SecurityHeaders.init(policy: "x") end
  end

  test "a directive drops empty sources and is 'none' with none left" do
    assert CSP.policy([{"img-src", ["'self'", nil, ""]}, {"frame-src", [nil]}, {"base-uri", []}]) ==
             "img-src 'self'; frame-src 'none'; base-uri 'none'"
  end

  test "an endpoint's socket source keeps a port only when it is not the default" do
    assert CSP.socket_source("https://admin.axonn.test") == "wss://admin.axonn.test"
    assert CSP.socket_source("https://admin.axonn.test:443") == "wss://admin.axonn.test"
    assert CSP.socket_source("http://localhost:4001") == "ws://localhost:4001"
  end

  test "a header set before the plug is kept unless the plug names it" do
    conn = conn(:get, "/") |> put_resp_header("x-frame-options", "DENY")
    conn = SecurityHeaders.call(conn, SecurityHeaders.init([]))

    assert get_resp_header(conn, "x-frame-options") == ["DENY"]
  end
end
