defmodule LagrangeHost.FirewallInboundTest do
  @moduledoc "`deployment/FR-298`: the inbound rules a declaration lists beside SSH."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @roles LagrangeHost.package_roles()
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @table ~s({"lagrange_default_slot_table": {"a": {"dist_port": 4370}}})
  @accounts ~s({"lagrange_accounts": {"serve": {"name": "shop"}}})

  defp input_chain(dir, inbound) do
    File.mkdir_p!(dir)
    dest = Path.join(dir, "nftables.conf")
    defaults = "@" <> Path.join(@roles, "firewall/defaults/main.yml")
    src = Path.join(@roles, "firewall/templates/nftables.conf.j2")
    rules = if inbound, do: [JSON.encode!(%{"lagrange_firewall_inbound" => inbound})], else: []

    {out, status} =
      System.cmd(
        LagrangeHost.priv() <> "/bin/render.sh",
        [src, dest, defaults, @table, @accounts, "lagrange_release_name=shop"] ++ rules,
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

  defp after_ssh(chain) do
    chain |> Enum.drop_while(&(&1 != "tcp dport 22 accept")) |> Enum.drop(1)
  end

  defp check(dir, inbound) do
    tasks = Path.join(@roles, "firewall/tasks/inbound.yml")

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      vars:
        lagrange_firewall_inbound: #{JSON.encode!(inbound)}
      tasks:
        - ansible.builtin.import_tasks: #{tasks}
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [{"ANSIBLE_NOCOLOR", "1"}, {"PYTHONDONTWRITEBYTECODE", "1"}]
    )
  end

  describe "deployment/FR-298/S1" do
    @describetag scenario: "deployment/FR-298/S1"
    @describetag subject: "deployment/FR-298/S1"

    test "each listed rule follows the SSH row, from its source when it names one",
         %{tmp_dir: dir} do
      inbound = [
        %{"port" => 3389, "source" => "130.17.24.252", "comment" => "RDP owner"},
        %{"port" => 51_820, "proto" => "udp", "source" => "2001:db8::/32", "comment" => "vpn"},
        %{"port" => 8443, "comment" => "status"}
      ]

      assert Enum.take(after_ssh(input_chain(dir, inbound)), 4) == [
               ~s(ip saddr 130.17.24.252 tcp dport 3389 accept comment "RDP owner"),
               ~s(ip6 saddr 2001:db8::/32 udp dport 51820 accept comment "vpn"),
               ~s(tcp dport 8443 accept comment "status"),
               "tcp dport { 80, 443 } accept"
             ]
    end

    test "an empty list renders the input chain the role rendered before", %{tmp_dir: dir} do
      assert input_chain(Path.join(dir, "empty"), []) ==
               input_chain(Path.join(dir, "unset"), nil)

      assert Enum.take(after_ssh(input_chain(Path.join(dir, "empty"), [])), 1) ==
               ["tcp dport { 80, 443 } accept"]
    end
  end

  describe "deployment/FR-298/S2" do
    @describetag scenario: "deployment/FR-298/S2"
    @describetag subject: "deployment/FR-298/S2"

    test "a listed rule with a bad proto or no port fails the play naming the rule",
         %{tmp_dir: dir} do
      for {rule, words} <- [
            {%{"port" => 3389, "proto" => "sctp", "comment" => "RDP owner"},
             ["sctp", "tcp or udp"]},
            {%{"proto" => "tcp", "comment" => "RDP owner"}, ["RDP owner", "port"]}
          ] do
        {out, status} = check(dir, [rule])

        refute status == 0, out
        for word <- words, do: assert(out =~ word, out)
      end
    end

    test "valid rules pass the check", %{tmp_dir: dir} do
      {out, status} =
        check(dir, [%{"port" => 3389, "source" => "130.17.24.252/32", "comment" => "RDP owner"}])

      assert status == 0, out
    end
  end
end
