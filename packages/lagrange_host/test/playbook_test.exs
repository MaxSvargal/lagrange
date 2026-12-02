defmodule LagrangeHost.PlaybookTest do
  @moduledoc "The playbook a product's manifests derive (`deployment/FR-277`, `FR-280`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @roles LagrangeHost.package_roles()

  defp product(dir, manifest) do
    root = Path.join(dir, "app")
    File.mkdir_p!(Path.join(root, "ops/ansible/inventory"))
    File.mkdir_p!(Path.join(root, "ops/ansible/roles"))
    File.write!(Path.join(root, "ops/host.exs"), ~s|%{release: "demo"}|)

    File.write!(Path.join(root, "ops/ansible/inventory/hosts.yml"), """
    all:
      hosts:
        box:
          ansible_host: 10.0.0.1
      children:
        platform:
          hosts:
            box:
    """)

    File.write!(Path.join(root, "ops/ansible/roles/roles.exs"), manifest)
    root
  end

  defp derive(root), do: LagrangeHost.Playbook.derive(LagrangeHost.load(root), root, [], [@roles])

  test "a declared cutover operation reaches the variables file", %{tmp_dir: dir} do
    root = product(dir, ~s|%{cutover: ["start %{product}-extra@%{slot}.service"]}|)

    assert derive(root)["group_vars/all/extensions.yml"] =~
             ~s|lagrange_cutover_operations: ["start %{product}-extra@%{slot}.service"]|
  end

  @tag scenario: "deployment/FR-277/S2"
  test "a broad cutover entry is refused, naming the manifest and the entry", %{tmp_dir: dir} do
    for entry <- [
          "restart *.service",
          "start other-thing.service",
          "kill %{product}.service",
          "start %{product}-x.service; rm -rf /",
          "start %{product}-x.socket"
        ] do
      root = product(dir, ~s|%{cutover: [#{inspect(entry)}]}|)

      error = assert_raise ArgumentError, fn -> derive(root) end
      assert error.message =~ Path.join(root, "ops/ansible/roles/roles.exs")
      assert error.message =~ inspect(entry)
    end
  end
end
