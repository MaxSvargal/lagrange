# guards: design/FR-336
defmodule LagrangeApp.RemoteIpTest do
  use ExUnit.Case, async: true

  alias LagrangeApp.RemoteIp

  defp conn(peer, forwarded),
    do: %{remote_ip: peer, req_headers: Enum.map(forwarded, &{"x-forwarded-for", &1})}

  test "a trusted proxy's last forwarded address is the client" do
    assert RemoteIp.client(conn({10, 0, 0, 2}, ["198.51.100.1, 203.0.113.9"])) ==
             {203, 0, 113, 9}
  end

  test "an untrusted peer is the client whatever it forwards" do
    assert RemoteIp.client(conn({203, 0, 113, 5}, ["198.51.100.1"])) == {203, 0, 113, 5}

    assert RemoteIp.client(conn({10, 0, 0, 2}, ["198.51.100.1"]), ["192.0.2.0/24"]) ==
             {10, 0, 0, 2}
  end

  test "a trusted proxy with no readable forwarded address is the client" do
    assert RemoteIp.client(conn({127, 0, 0, 1}, [])) == {127, 0, 0, 1}
    assert RemoteIp.client(conn({127, 0, 0, 1}, ["not an address"])) == {127, 0, 0, 1}
  end

  test "ranges match by prefix, family and single address" do
    assert RemoteIp.in_range?({172, 31, 255, 1}, "172.16.0.0/12")
    refute RemoteIp.in_range?({172, 32, 0, 1}, "172.16.0.0/12")
    assert RemoteIp.in_range?({0xFD00, 0, 0, 0, 0, 0, 0, 1}, "fc00::/7")
    refute RemoteIp.in_range?({127, 0, 0, 1}, "::1/128")
    assert RemoteIp.in_any?({192, 0, 2, 7}, ["10.0.0.0/8", "192.0.2.7"])
  end
end
