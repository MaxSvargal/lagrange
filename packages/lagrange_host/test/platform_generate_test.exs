# protects: deployment/FR-459, the playbook writes each estate host's loop rows, steward
# entries and inventory address from ops/platform.exs, refuses a key declared twice and the
# loop_host role installs the estate as the host copy
defmodule LagrangeHost.PlatformGenerateTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)
  @role Path.expand("../priv/ansible/roles/loop_host", __DIR__)
  @loop_rows "ops/ansible/inventory/group_vars/all/loop.yml"

  @estate """
  %{
    version: 1,
    hosts: %{
      "dev" => [address: "host.test", user: "op", prepush: [dir: "/home/op/prepush", seats: 2]]
    },
    repos: %{
      "kit" => [
        role: :platform,
        host: "dev",
        public: "https://example.test/kit.git",
        forward: [to: :public]
      ],
      "shop" => [
        role: :product,
        host: "dev",
        pins: [kit: [raise: :manual]],
        forward: [never: "a person pushes"],
        steward: [[id: "shop-deps", action: "deps.update"]]
      ]
    }
  }
  """

  defp root(dir, rows \\ nil) do
    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)
    File.write!(Path.join(root, "ops/platform.exs"), @estate)
    if rows, do: File.write!(Path.join(root, @loop_rows), rows)
    root
  end

  defp derive(root) do
    config = LagrangeHost.load(root)
    {config, LagrangeHost.Playbook.derive(config, root, [], [LagrangeHost.package_roles()])}
  end

  defp rows(text) do
    text
    |> String.split("\n")
    |> Enum.flat_map(fn
      "  - " <> row -> [JSON.decode!(row)]
      _line -> []
    end)
    |> Map.new(&{&1["name"], &1})
  end

  describe "deployment/FR-459/S1" do
    @describetag scenario: "deployment/FR-459/S1"

    test "rows, policy and address come from the estate", %{tmp_dir: dir} do
      root = root(dir)
      {config, files} = derive(root)
      out = LagrangeHost.Playbook.dir(config, root)
      LagrangeHost.Playbook.write(out, files)

      platform = files["inventory/group_vars/all/platform.yml"]
      rows = rows(platform)

      assert rows["kit"]["forward"] == "https://example.test/kit.git"
      assert rows["kit"]["git_insteadof"] == ["https://example.test/kit.git"]
      assert rows["kit"]["branch"] == "main"
      refute Map.has_key?(rows["shop"], "forward")
      assert platform =~ ~s(lagrange_platform_estate: "ops/platform.exs")
      assert platform =~ ~s(repo: \\"shop\\")
      assert platform =~ ~s(id: \\"shop-deps\\")

      hosts = files["inventory/hosts.yml"]
      assert hosts =~ ~s(ansible_host: "host.test")
      assert hosts =~ ~s(ansible_user: "op")
      refute hosts =~ "192.0.2.20"
      assert hosts =~ "    loop:\n      hosts:\n        dev:"

      {_config, again} = derive(root)
      assert again == files
      assert LagrangeHost.Playbook.drift(out, again) == []
    end

    test "the merged rows keep the hand-written rows and add the estate's", %{tmp_dir: dir} do
      root = root(dir)
      {config, files} = derive(root)
      LagrangeHost.Playbook.write(LagrangeHost.Playbook.dir(config, root), files)

      assert {:ok, rows} = LagrangeHost.Inventory.loop_rows(config, root)
      names = Enum.map(rows.repos, & &1["name"])
      assert "lagrange" in names
      assert "kit" in names
      assert "shop" in names
    end

    test "without the estate the playbook writes no platform file", %{tmp_dir: dir} do
      root = root(dir)
      File.rm!(Path.join(root, "ops/platform.exs"))
      {_config, files} = derive(root)

      refute Map.has_key?(files, "inventory/group_vars/all/platform.yml")
      refute Map.has_key?(files, "inventory/hosts.yml")
    end
  end

  describe "deployment/FR-459/S2" do
    @describetag scenario: "deployment/FR-459/S2"

    test "a key declared twice is refused", %{tmp_dir: dir} do
      root =
        root(dir, """
        lagrange_loop_group: loopers
        lagrange_loop_owner: {name: dev1, weekly_tokens: 1000000}
        lagrange_loop_repos:
          - {name: lagrange, branch: develop}
          - {name: shop, branch: develop}
        lagrange_loop_claude_accounts:
          - {name: dev1}
        """)

      error = assert_raise ArgumentError, fn -> derive(root) end

      assert error.message =~ "shop"
      assert error.message =~ "branch"
      assert error.message =~ "ops/platform.exs"
      assert error.message =~ "group_vars/all/loop.yml"
    end

    test "a hand-written steward entry of a repository the estate covers is refused",
         %{tmp_dir: dir} do
      root =
        root(dir, """
        lagrange_loop_group: loopers
        lagrange_loop_owner: {name: dev1, weekly_tokens: 1000000}
        lagrange_loop_repos:
          - {name: lagrange, branch: develop}
        lagrange_loop_claude_accounts:
          - {name: dev1}
        lagrange_steward_policy: '[allow: [[id: "x", repo: "shop"]]]'
        """)

      error = assert_raise ArgumentError, fn -> derive(root) end

      assert error.message =~ ~s(repo: "shop")
      assert error.message =~ "ops/platform.exs"
      assert error.message =~ "group_vars/all/loop.yml"
    end
  end

  describe "deployment/FR-459/S3" do
    @describetag scenario: "deployment/FR-459/S3"

    test "the role installs the host copy", %{tmp_dir: _dir} do
      tasks = YamlElixir.read_from_file!(Path.join(@role, "tasks/platform.yml"))
      copies = Enum.filter(tasks, &Map.has_key?(&1, "ansible.builtin.copy"))

      assert [copy] = copies
      assert copy["ansible.builtin.copy"]["dest"] == "/etc/lagrange/platform.exs"
      assert copy["ansible.builtin.copy"]["owner"] == "root"
      assert copy["ansible.builtin.copy"]["mode"] == "0644"
      assert copy["ansible.builtin.copy"]["content"] =~ "lagrange_platform_commit"

      for task <- tasks, key <- ~w(ansible.builtin.command ansible.builtin.shell command shell) do
        refute Map.has_key?(task, key)
      end

      main = File.read!(Path.join(@role, "tasks/main.yml"))
      assert main =~ "platform.yml"
    end
  end
end
