# guards: design/FR-335, a forwarded address counts only from a trusted proxy
defmodule LagrangePayments.RemoteIpTest do
  use ExUnit.Case, async: true

  alias LagrangePayments.RemoteIp

  defp request(peer, forwarded \\ nil) do
    conn = Plug.Test.conn(:post, "/payments/yookassa/webhook") |> Map.put(:remote_ip, peer)
    if forwarded, do: Plug.Conn.put_req_header(conn, "x-forwarded-for", forwarded), else: conn
  end

  test "a public peer is the client, whatever it forwards" do
    assert RemoteIp.client(request({203, 0, 113, 9}, "185.71.76.10")) == {203, 0, 113, 9}
    assert RemoteIp.client(request({8, 8, 8, 8})) == {8, 8, 8, 8}
  end

  test "behind a private-network proxy the last forwarded address is the client" do
    assert RemoteIp.client(request({172, 17, 0, 1}, "185.71.76.10")) == {185, 71, 76, 10}
    assert RemoteIp.client(request({127, 0, 0, 1}, "1.2.3.4, 185.71.76.10")) == {185, 71, 76, 10}
    assert RemoteIp.client(request({10, 0, 0, 2}, "not-an-address")) == {10, 0, 0, 2}
  end

  test "the trusted proxies are configurable" do
    Application.put_env(:lagrange_payments, :trusted_proxies, ["198.51.100.7"])
    on_exit(fn -> Application.delete_env(:lagrange_payments, :trusted_proxies) end)

    assert RemoteIp.client(request({198, 51, 100, 7}, "185.71.76.10")) == {185, 71, 76, 10}
    assert RemoteIp.client(request({172, 17, 0, 1}, "185.71.76.10")) == {172, 17, 0, 1}
  end

  test "ranges match by prefix, for both address families" do
    assert RemoteIp.in_range?({185, 71, 76, 31}, "185.71.76.0/27")
    refute RemoteIp.in_range?({185, 71, 76, 32}, "185.71.76.0/27")
    assert RemoteIp.in_range?({77, 75, 156, 11}, "77.75.156.11")
    refute RemoteIp.in_range?({77, 75, 156, 12}, "77.75.156.11")
    assert RemoteIp.in_range?({0x2A02, 0x5180, 0, 0, 0, 0, 0, 1}, "2a02:5180::/32")
    refute RemoteIp.in_range?({0x2A02, 0x5181, 0, 0, 0, 0, 0, 1}, "2a02:5180::/32")
    refute RemoteIp.in_range?({185, 71, 76, 1}, "2a02:5180::/32")
  end
end
