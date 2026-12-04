# protects: deployment/FR-1614, a renamed role variable or map key is read under its old name until its table row's
# date, and a diff that drops a default's name or key with no row fails role_render
defmodule LagrangeHost.OldNamesTableTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @roles LagrangeHost.package_roles()

  defp ansible_core do
    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))
    version
  end

  @tag :local_play
  @tag scenario: "deployment/FR-1614/S1"
  test "an old map key still renders under its new key, named once", %{tmp_dir: dir} do
    rows = [
      %{
        old: "lagrange_loop_lane_gate_max_seconds.heavy_s",
        new: "lagrange_loop_lane_gate_max_seconds.heavy",
        until: Date.to_iso8601(Date.add(Date.utc_today(), 30))
      }
    ]

    File.write!(Path.join(dir, "inventory.yml"), """
    all:
      hosts:
        localhost:
          ansible_connection: local
          lagrange_loop_lane_gate_max_seconds: {precommit: 3600, heavy_s: 7200}
    """)

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      gather_facts: false
      vars:
        lagrange_acct_lane_gate_repo: demo
        lagrange_acct_lane_gate_path: #{dir}/clone
        lagrange_acct_logs: #{dir}/logs
        lagrange_acct_lane_gate_passes: ""
        lagrange_loop_as: /usr/local/bin/lagrange-as
        lagrange_loop_lane_gate_seats: 1
        lagrange_loop_lane_gate_floor: 1
        lagrange_loop_lane_gate_orphan_seconds: 300
        lagrange_loop_lane_gate_max_queue_seconds: 600
        lagrange_loop_browser: ""
        lagrange_lane_gate_row: {}
      tasks:
        - ansible.builtin.include_role:
            name: base
            tasks_from: old_names
        - ansible.builtin.template:
            src: #{@roles}/loop_host/templates/lane-gate.env.j2
            dest: #{dir}/lane-gate.env
    """)

    {out, status} =
      LagrangeHost.LocalPlay.cmd(
        [
          "--from",
          "ansible-core==#{ansible_core()}",
          "ansible-playbook",
          "-i",
          "inventory.yml",
          "play.yml",
          "-e",
          JSON.encode!(%{lagrange_old_name_rows: rows})
        ],
        cd: dir,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"ANSIBLE_ROLES_PATH", @roles}
        ]
      )

    assert status == 0, out
    env = File.read!(Path.join(dir, "lane-gate.env"))
    assert env =~ ~r/^LANE_GATE_MAX_S_HEAVY=7200$/m, env
    assert env =~ ~r/^LANE_GATE_MAX_S_PRECOMMIT=3600$/m, env

    assert [_] =
             Regex.scan(~r/lagrange_loop_lane_gate_max_seconds\.heavy_s is read until/, out),
           out
  end

  defp git(dir, args) do
    {out, 0} = System.cmd("git", ["-C", dir | args], stderr_to_stdout: true)
    String.trim(out)
  end

  defp defaults(root, keys) do
    path = Path.join(root, "packages/demo_host/priv/ansible/roles/demo/defaults/main.yml")
    File.mkdir_p!(Path.dirname(path))

    File.write!(
      path,
      "lagrange_demo_flag: true\nlagrange_loop_lane_gate_max_seconds:\n" <>
        Enum.map_join(keys, &"  #{&1}: 3600\n")
    )
  end

  defp repo(dir) do
    root = Path.join(dir, "repo")
    File.mkdir_p!(root)
    git(root, ~w(init -q -b main))
    git(root, ~w(config user.email t@example.com))
    git(root, ~w(config user.name t))
    defaults(root, ~w(precommit heavy))
    git(root, ~w(add -A))
    git(root, ~w(commit -q -m base))
    git(root, ~w(checkout -q -b lane))
    root
  end

  @tag scenario: "deployment/FR-1614/S2"
  test "a renamed default key with no table row is refused naming the key and the table", %{
    tmp_dir: dir
  } do
    root = repo(dir)
    defaults(root, ~w(precommit heavy_s))

    assert {:error, message} = LagrangeHost.RoleRenames.check(root, "main")
    assert message =~ "lagrange_loop_lane_gate_max_seconds.heavy", message
    refute message =~ "heavy_s", message
    assert message =~ "packages/lagrange_host/priv/ansible/roles/base/vars/old_names.yml", message
  end

  test "a renamed default key with a table row passes", %{tmp_dir: dir} do
    root = repo(dir)
    defaults(root, ~w(precommit heavy_s))
    table = Path.join(root, LagrangeHost.RoleRenames.table())
    File.mkdir_p!(Path.dirname(table))

    File.write!(table, """
    lagrange_old_name_rows:
      - {old: lagrange_loop_lane_gate_max_seconds.heavy, new: lagrange_loop_lane_gate_max_seconds.heavy_s, until: "2027-01-31"}
    """)

    assert LagrangeHost.RoleRenames.check(root, "main") == :ok
  end
end
