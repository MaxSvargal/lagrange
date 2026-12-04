defmodule LagrangeHost.PlaybookTest do
  @moduledoc "The playbook a product's manifests derive (`deployment/FR-095`, `FR-277`, `FR-280`)."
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

  test "deployment/FR-095: maps and lists in the variables file are flow collections yamllint accepts",
       %{tmp_dir: dir} do
    value = %{"b" => ["one, two", "key: value"], "a" => 1, "c" => [%{"n" => "x,y"}]}

    root =
      product(dir, """
      %{vars: %{"lagrange_flow" => #{inspect(value)}, "lagrange_names" => ["p", "q"]}}
      """)

    text = derive(root)["group_vars/all/extensions.yml"]

    assert text =~
             ~s|lagrange_flow: {"a": 1, "b": ["one, two", "key: value"], "c": [{"n": "x,y"}]}\n|

    assert text =~ ~s|lagrange_names: ["p", "q"]\n|
    assert YamlElixir.read_from_string!(text)["lagrange_flow"] == value
  end

  @tag scenario: "deployment/FR-280/S1"
  test "the gateway plays come from the kernel's and hosting's manifests", %{tmp_dir: dir} do
    root = product(dir, "%{}")

    File.write!(
      Path.join(root, "ops/ansible/inventory/hosts.yml"),
      "all:\n  hosts:\n    box:\n      ansible_host: 10.0.0.1\n    gw:\n      ansible_host: 10.0.0.2\n" <>
        "  children:\n    platform:\n      hosts:\n        box:\n    gateway:\n      hosts:\n        gw:\n"
    )

    site =
      LagrangeHost.Playbook.derive(LagrangeHost.load(root), root, [Lagrange.Hosting.Extension], [
        @roles,
        Path.expand("../../lagrange_hosting/priv/ansible/roles", __DIR__)
      ])["site.yml"]
      |> YamlElixir.read_from_string!()

    roles = fn hosts ->
      for play <- site,
          play["hosts"] == hosts,
          task <- play["tasks"] || [],
          role = task["ansible.builtin.import_role"] || task["ansible.builtin.include_role"],
          do: Enum.join([role["name"] | List.wrap(role["tasks_from"])], ":")
    end

    assert roles.("platform:gateway") == ["wireguard"]
    assert "gateway:platform_key" in roles.("platform")
    assert roles.("gateway") == ~w(access base firewall gateway)
  end

  defp ci_roles(dir, manifest) do
    root = product(dir, manifest)

    File.write!(
      Path.join(root, "ops/ansible/inventory/hosts.yml"),
      "all:\n  hosts:\n    box:\n      ansible_host: 10.0.0.1\n" <>
        "  children:\n    platform:\n      hosts:\n        box:\n    ci:\n      hosts:\n        box:\n"
    )

    for play <- YamlElixir.read_from_string!(derive(root)["site.yml"]), play["hosts"] == "ci" do
      for task <- play["tasks"], do: task["ansible.builtin.import_role"]["name"]
    end
  end

  @tag scenario: "deployment/FR-280/S2"
  test "an inventory with a ci group gets no CI play unless the product names its roles", %{
    tmp_dir: dir
  } do
    assert ci_roles(Path.join(dir, "none"), "%{}") == []
    assert ci_roles(Path.join(dir, "named"), ~s|%{ci: ["ci"]}|) == [["ci"]]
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
