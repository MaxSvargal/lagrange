defmodule LagrangeHostTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp product(root, release \\ "demo") do
    put(root, "ops/host.exs", inspect(%{release: release, roles: "ops/host_roles"}))
    put(root, "ops/ansible/tools.pin", "ANSIBLE_CORE=2.18.6\n")
    put(root, "ops/ansible/ansible.cfg", "[defaults]\nretry_files_enabled = False\n")

    put(
      root,
      "ops/ansible/inventory/hosts.yml",
      "all:\n  hosts:\n    localhost:\n      ansible_connection: local\n"
    )

    put(
      root,
      "ops/ansible/site.yml",
      "- hosts: all\n  gather_facts: false\n  become: false\n  roles: [base]\n"
    )

    LagrangeHost.load(root)
  end

  defp put(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  describe "deployment/FR-083/S3: a product's own role overrides the package's" do
    @describetag scenario: "deployment/FR-083/S3"

    test "the product's roles come first on the roles path", %{tmp_dir: root} do
      config = product(root)
      put(root, "ops/host_roles/base/tasks/main.yml", "- ansible.builtin.meta: noop\n")

      [first, second | _others] = config |> LagrangeHost.roles_path(root) |> String.split(":")

      assert first == Path.join(root, "ops/host_roles")
      assert second == LagrangeHost.package_roles()
      assert File.dir?(Path.join(second, "base"))
    end

    test "host.converge runs the product's role named like a package role", %{tmp_dir: root} do
      if System.find_executable("uvx") == nil, do: flunk("uvx is the pinned Ansible runner")

      config = product(root)

      put(root, "ops/host_roles/base/tasks/main.yml", """
      - name: The product's own base role
        ansible.builtin.debug:
          msg: ran the product base
      """)

      {exe, args, opts} = LagrangeHost.converge(config, root, check: true)
      assert exe == "uvx"
      {out, status} = LagrangeHost.LocalPlay.cmd(args, opts)

      assert status == 0, out
      assert out =~ "ran the product base"
    end
  end

  describe "deployment/FR-083/S1: a second product deploys with data alone" do
    @describetag scenario: "deployment/FR-083/S1"

    @tag timeout: 300_000
    test "the demo product is built, sealed and current from its own data", %{tmp_dir: work} do
      assert {:ok, report} =
               LagrangeHost.Rehearse.run(LagrangeHost.Rehearse.fixture("demo"), work)

      assert report.release == "demo"
      assert report.current == report.sha
    end
  end

  describe "deployment/FR-209/S7: the status reader comes from the product's data" do
    @describetag scenario: "deployment/FR-209/S7"

    @tag subject: "deployment/FR-209/S7"
    test "an owner reads lagrange-status, a guest its own reader", %{tmp_dir: root} do
      assert LagrangeHost.host_command(product(root), :status) == [
               "sudo",
               "/usr/local/bin/lagrange-status"
             ]

      put(root, "ops/host.exs", inspect(%{release: "shop", status: "/usr/local/bin/shop-status"}))

      assert LagrangeHost.host_command(LagrangeHost.load(root), :status) == [
               "sudo",
               "/usr/local/bin/shop-status"
             ]
    end
  end

  describe "load/1" do
    test "a host.exs without a release is refused", %{tmp_dir: root} do
      put(root, "ops/host.exs", "%{}")

      assert_raise ArgumentError, ~r/names no `release`/, fn -> LagrangeHost.load(root) end
    end

    test "the Ansible release comes from the pin file", %{tmp_dir: root} do
      config = product(root)

      assert LagrangeHost.ansible_core(config, root) == "2.18.6"
    end

    @tag scenario: "deployment/FR-278/S1"
    test "a product with no pin file runs the package's Ansible", %{tmp_dir: root} do
      config = product(root)
      File.rm!(Path.expand(config.pin, root))

      [_, version] =
        Regex.run(
          ~r/^ANSIBLE_CORE=(\S+)$/m,
          File.read!(Path.join(LagrangeHost.priv(), "ansible/tools.pin"))
        )

      assert LagrangeHost.ansible_core(config, root) == version
    end
  end
end
