# protects: deployment/FR-2208 the adoption script copies a hand-made config's `proxies:` into a 0600 provider file
# and prints only their count, keeps an existing provider file, and with nothing to adopt writes nothing and exits 3.
# Plain ExUnit: the script is the part of the role that a converged host's suite can run without Ansible.
defmodule LagrangeHost.EgressProxyAdoptTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @adopt Path.join(LagrangeHost.package_roles(), "egress_proxy/files/lagrange-egress-adopt")

  @hand_made """
  secret: fixture-controller-secret
  proxies:
    - {name: up-a, type: vless, server: 192.0.2.11, port: 443, uuid: 00000000-0000-4000-8000-00000000000a}
    - {name: up-b, type: vless, server: 192.0.2.12, port: 443, uuid: 00000000-0000-4000-8000-00000000000b}
  rules: [MATCH,hand]
  """

  defp adopt(args), do: System.cmd(@adopt, args, stderr_to_stdout: true)

  test "two proxies move, printed as a count only, and a second run keeps the file", %{
    tmp_dir: dir
  } do
    hand = Path.join(dir, "hand.yaml")
    File.write!(hand, @hand_made)
    provider = Path.join(dir, "upstream.yaml")

    assert {"adopted 2\n", 0} = adopt([provider, hand])
    {:ok, held} = YamlElixir.read_from_file(provider)
    assert Map.keys(held) == ["proxies"]
    assert Enum.map(held["proxies"], & &1["name"]) == ["up-a", "up-b"]
    assert Bitwise.band(File.stat!(provider).mode, 0o777) == 0o600
    refute File.read!(provider) =~ "fixture-controller-secret"
    assert File.read!(hand) == @hand_made

    before = File.read!(provider)
    File.write!(hand, "proxies: [{name: other, type: socks5, server: 127.0.0.1, port: 1}]\n")
    assert {"kept\n", 0} = adopt([provider, hand])
    assert File.read!(provider) == before
  end

  test "nothing to adopt writes nothing and names the file to write", %{tmp_dir: dir} do
    empty = Path.join(dir, "empty.yaml")
    File.write!(empty, "rules: []\n")
    provider = Path.join(dir, "upstream.yaml")

    for args <- [[provider, empty], [provider], [provider, Path.join(dir, "missing.yaml")]] do
      {out, 3} = adopt(args)
      refute File.exists?(provider)
      refute out =~ "192.0.2"
    end

    assert {"nothing to adopt: write " <> _, 3} = adopt([provider, empty])
  end
end
