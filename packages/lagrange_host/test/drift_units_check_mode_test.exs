defmodule LagrangeHost.DriftUnitsCheckModeTest do
  @moduledoc "`deployment/FR-309`: `--check` on a host without the drift units reports them and enables none."
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  defp ansible_core do
    [_, version] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))
    version
  end

  defp systemctl_without_units(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    systemctl = Path.join(bin, "systemctl")

    File.write!(systemctl, """
    #!/bin/sh
    printf '%s\\n' "$*" >> '#{argv_log(dir)}'
    for a; do
      case $a in
        show) printf 'LoadState=not-found\\nActiveState=inactive\\nSubState=dead\\nUnitFileState=\\n'; exit 0 ;;
      esac
    done
    exit 0
    """)

    File.chmod!(systemctl, 0o755)
    bin
  end

  defp argv_log(dir), do: Path.join(dir, "systemctl.argv")

  defp check(dir) do
    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      vars:
        lagrange_product: demo
        lagrange_host_tenant: true
        lagrange_drift_tree: #{dir}/build
      tasks:
        - ansible.builtin.include_role:
            name: drift
            tasks_from: units.yml
    """)

    LagrangeHost.LocalPlay.cmd(
      ["--from", "ansible-core==#{ansible_core()}", "ansible-playbook", "-i", "localhost,"] ++
        ["--check", "play.yml"],
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"PATH", systemctl_without_units(dir) <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  @tag scenario: "deployment/FR-309/S1"
  test "--check reports the drift units as changed and enables neither", %{tmp_dir: dir} do
    assert {out, 0} = check(dir)
    assert out =~ "changed: [localhost] => (item=path)"
    refute out =~ "Could not find the requested service"

    calls = dir |> argv_log() |> File.read!() |> String.split("\n", trim: true)
    assert calls != []
    assert Enum.reject(calls, &(&1 =~ ~r/\benable\b.*\.(timer|path)\b/)) == calls
  end
end
