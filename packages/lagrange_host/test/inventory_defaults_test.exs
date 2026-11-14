defmodule LagrangeHost.InventoryDefaultsTest do
  @moduledoc "`deployment/FR-278`: the framework defaults the host facts a product's inventory used to copy, and the inventory still wins."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  defp facts(root, group_vars) do
    File.mkdir_p!(Path.join(root, "inventory/group_vars/all"))

    File.write!(
      Path.join(root, "inventory/hosts.yml"),
      "platform:\n  hosts:\n    localhost:\n      ansible_connection: local\n"
    )

    File.write!(Path.join(root, "inventory/group_vars/all/product.yml"), group_vars)

    File.write!(
      Path.join(root, "play.yml"),
      JSON.encode!([
        %{
          hosts: "platform",
          gather_facts: false,
          roles: ["host_context"],
          tasks: [
            %{
              "ansible.builtin.debug" => %{
                "msg" =>
                  "SLOTS {{ lagrange_default_slot_table | dict2items | map(attribute='value.port_base') | join(',') }} " <>
                    "MISE {{ lagrange_mise_data }} RESTART {{ lagrange_restart_services }} " <>
                    "WG {{ lagrange_wireguard_enabled }} TOTAL {{ lagrange_total_mb }}"
              }
            }
          ]
        }
      ])
    )

    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    {out, status} =
      LagrangeHost.LocalPlay.cmd(
        ["--from", "ansible-core==#{version}", "ansible-playbook", "-i", "inventory"] ++
          ["play.yml", "-e", ~s({"ansible_facts": {"memtotal_mb": 8000}})],
        cd: root,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
          {"LAGRANGE_PRODUCT", nil}
        ]
      )

    assert status == 0, out
    out
  end

  @tag scenario: "deployment/FR-278/S1"
  test "an inventory naming only the product gets the slots, paths and budget", %{tmp_dir: root} do
    out = facts(root, "lagrange_release_name: shop\n")
    assert out =~ "SLOTS 4000,4100 MISE /opt/shop/mise RESTART True WG False TOTAL 8000"
  end

  @tag scenario: "deployment/FR-278/S2"
  test "a slot table in the inventory replaces the default", %{tmp_dir: root} do
    out =
      facts(root, """
      lagrange_release_name: shop
      lagrange_default_slot_table:
        a: {port_base: 4200, dist_port: 4570}
        b: {port_base: 4300, dist_port: 4670}
      """)

    assert out =~ "SLOTS 4200,4300 "
  end
end
