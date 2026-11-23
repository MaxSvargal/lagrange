# protects: a loop host converge as a non-root key login hardens sshd, and one as root does not (deployment/FR-472)
defmodule LagrangeHost.HostConvergeAdminVerifiedTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)

  defp root(dir, user) do
    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)
    inventory = Path.join(root, "ops/ansible/inventory/hosts.yml")

    File.write!(
      inventory,
      String.replace(
        File.read!(inventory),
        "      ansible_host: 192.0.2.20\n",
        "      ansible_host: 192.0.2.20\n      ansible_user: #{user}\n"
      )
    )

    config = LagrangeHost.load(root)
    derived = LagrangeHost.Playbook.derive(config, root, [], [LagrangeHost.package_roles()])
    LagrangeHost.Playbook.write(LagrangeHost.Playbook.dir(config, root), derived)
    root
  end

  defp planned(root) do
    test = self()

    File.cd!(root, fn ->
      capture_io(fn ->
        Mix.Tasks.Host.Converge.run(["--dry-run"],
          tools: fn _, _ -> :ok end,
          runner: fn _exe, args, _opts ->
            send(test, {:args, args})
            {"", 0}
          end,
          dirs: [LagrangeHost.package_roles()]
        )
      end)
    end)

    assert_received {:args, args}
    args
  end

  @tag scenario: "deployment/FR-472/S1"
  test "a converge as a non-root owner hardens", %{tmp_dir: dir} do
    args = planned(root(dir, "admin"))
    assert Enum.chunk_every(args, 2, 1) |> Enum.member?(["-e", "lagrange_admin_verified=true"])
  end

  @tag scenario: "deployment/FR-472/S2"
  test "a converge as root does not", %{tmp_dir: dir} do
    args = planned(root(dir, "root"))
    refute Enum.any?(args, &(&1 =~ "lagrange_admin_verified"))
  end
end
