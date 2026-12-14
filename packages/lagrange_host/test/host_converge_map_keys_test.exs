# protects: deployment/FR-1613, a converge refuses an inventory map variable whose keys are not its role default's,
# naming the variable, the file and line, the unknown and the missing keys, before Ansible runs
defmodule LagrangeHost.HostConvergeMapKeysTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)

  defp root(dir, keys) do
    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)
    inventory = Path.join(root, "ops/ansible/inventory/hosts.yml")

    File.write!(
      inventory,
      String.replace(
        File.read!(inventory),
        "      ansible_host: 192.0.2.20\n",
        "      ansible_host: 192.0.2.20\n      ansible_user: admin\n"
      )
    )

    host_vars = Path.join(root, "ops/ansible/inventory/host_vars/dev.yml")
    File.mkdir_p!(Path.dirname(host_vars))

    File.write!(
      host_vars,
      "lagrange_loop_group: loopers\nlagrange_loop_lane_gate_max_seconds:\n" <>
        Enum.map_join(keys, &"  #{&1}: 3600\n")
    )

    config = LagrangeHost.load(root)
    derived = LagrangeHost.Playbook.derive(config, root, [], [LagrangeHost.package_roles()])
    LagrangeHost.Playbook.write(LagrangeHost.Playbook.dir(config, root), derived)
    root
  end

  defp converge(root) do
    test = self()

    File.cd!(root, fn ->
      capture_io(fn ->
        Mix.Tasks.Host.Converge.run(["--dry-run"],
          tools: fn _, _ -> :ok end,
          runner: fn exe, _args, _opts ->
            send(test, {:ran, exe})
            {"", 0}
          end,
          dirs: [LagrangeHost.package_roles()]
        )
      end)
    end)
  end

  @tag scenario: "deployment/FR-1613/S1"
  test "a renamed map key is refused before Ansible", %{tmp_dir: dir} do
    root = root(dir, ~w(precommit heavy_s))

    error = assert_raise Mix.Error, fn -> converge(root) end

    assert error.message =~ "lagrange_loop_lane_gate_max_seconds", error.message
    assert error.message =~ "host_vars/dev.yml:2", error.message
    assert error.message =~ "unknown key heavy_s (closest: heavy)", error.message
    assert error.message =~ "missing key heavy", error.message
    refute_received {:ran, _}
  end

  @tag scenario: "deployment/FR-1613/S2"
  test "a matching map passes and the converge goes on to Ansible", %{tmp_dir: dir} do
    root = root(dir, ~w(precommit heavy))

    converge(root)

    assert_received {:ran, _}
  end

  test "a key added beside every default key passes", %{tmp_dir: dir} do
    root = root(dir, ~w(precommit heavy extra))

    converge(root)

    assert_received {:ran, _}
  end
end
