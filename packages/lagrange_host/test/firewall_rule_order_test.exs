defmodule LagrangeHost.FirewallRuleOrderTest do
  @moduledoc """
  `deployment/FR-071`: loopback is accepted before conntrack can call a FIN
  invalid, or epmd keeps the name of a node that exited.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @roles LagrangeHost.package_roles()
  @table ~s({"lagrange_default_slot_table": {"a": {"dist_port": 4370}}})
  @accounts ~s({"lagrange_accounts": {"serve": {"name": "shop"}}})

  defp input_chain(dir) do
    dest = Path.join(dir, "nftables.conf")
    defaults = "@" <> Path.join(@roles, "firewall/defaults/main.yml")
    src = Path.join(@roles, "firewall/templates/nftables.conf.j2")

    {out, status} =
      System.cmd(
        LagrangeHost.priv() <> "/bin/render.sh",
        [src, dest, defaults, @table, @accounts, "lagrange_release_name=shop"],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out

    [_, rest] = dest |> File.read!() |> String.split("chain input {")
    [chain, _] = String.split(rest, "chain forward {")

    chain
    |> String.split("\n", trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "#")))
  end

  describe "deployment/FR-071" do
    test "loopback is accepted ahead of the conntrack rules", %{tmp_dir: dir} do
      assert Enum.take(input_chain(dir), 5) == [
               "type filter hook input priority filter; policy drop;",
               ~s(counter comment "shop-managed-ruleset"),
               "iif lo accept",
               "ct state established,related accept",
               "ct state invalid drop"
             ]
    end
  end
end
