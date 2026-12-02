# protects: what the inventory reads answer, pinned before they share one load (read-a-host-inventory-once-per-command 1.1)
defmodule LagrangeHost.InventoryLoadCharacterizationTest do
  use ExUnit.Case, async: true

  alias LagrangeHost.Inventory

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @inventory "ops/ansible/inventory/hosts.yml"

  @hosts """
  all:
    hosts:
      box:
        ansible_host: 10.0.0.1
        ansible_user: max
    vars:
      shared: from-all
      flag: false
      lagrange_loop_owner:
        name: dev1
    children:
      loop:
        hosts:
          box:
        vars:
          shared: from-loop
          second: from-loop
          lagrange_loop_owner:
            name: dev2
  """

  @group_all """
  shared: from-group-all
  second: from-group-all
  third: from-group-all
  flag: x
  """

  @group_loop """
  shared: from-group-loop
  second: from-group-loop
  third: from-group-loop
  fourth: from-group-loop
  """

  defp write(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp fixture(root) do
    write(root, @inventory, @hosts)
    write(root, "ops/ansible/inventory/group_vars/all/a.yml", @group_all)
    write(root, "ops/ansible/inventory/group_vars/loop/b.yml", @group_loop)
    %{inventory: @inventory, kind: :loop_host, fleet: nil}
  end

  defp lookup(config, root, name) do
    value = Inventory.value(config, root, name)
    assert Inventory.loop_var(config, root, name) == value
    value
  end

  describe "the first source holding a name wins" do
    test "all.vars, then loop.vars, then group_vars/all, then group_vars/loop", %{tmp_dir: root} do
      config = fixture(root)

      assert lookup(config, root, "shared") == "from-all"
      assert lookup(config, root, "second") == "from-loop"
      assert lookup(config, root, "third") == "from-group-all"
      assert lookup(config, root, "fourth") == "from-group-loop"
      assert lookup(config, root, "absent") == nil
    end

    test "a false value falls through to the next source", %{tmp_dir: root} do
      config = fixture(root)

      assert lookup(config, root, "flag") == "x"
    end

    test "an unreadable inventory file still reads its group_vars", %{tmp_dir: root} do
      config = fixture(root)
      File.rm!(Path.join(root, @inventory))

      assert lookup(config, root, "shared") == "from-group-all"
    end
  end

  describe "resolve, plays and loop_rows over the same files" do
    test "resolve takes the only loop host", %{tmp_dir: root} do
      config = fixture(root)

      assert {:ok, %{name: "box", ssh: "max@10.0.0.1"}} = Inventory.resolve(config, root)
    end

    test "a missing inventory file is refused naming it", %{tmp_dir: root} do
      config = fixture(root)
      File.rm!(Path.join(root, @inventory))

      assert {:error, message} = Inventory.resolve(config, root)
      assert message =~ Path.expand(@inventory, root)
    end

    test "a loop host without tenants plays the loop play", %{tmp_dir: root} do
      config = fixture(root)

      assert Inventory.plays(config, root) == {:ok, [:loop]}
    end

    test "loop_rows takes the owner of the first source", %{tmp_dir: root} do
      config = fixture(root)

      assert {:ok, %{owner: %{"name" => "dev1"}, repos: [], claude: []}} =
               Inventory.loop_rows(config, root)
    end

    test "the struct forms answer what the path forms answer", %{tmp_dir: root} do
      config = fixture(root)
      inventory = Inventory.load(config, root)

      assert Inventory.resolve(inventory, config, nil) == Inventory.resolve(config, root)
      assert Inventory.plays(inventory, config) == Inventory.plays(config, root)
      assert Inventory.loop_rows(inventory) == Inventory.loop_rows(config, root)
      assert Inventory.allocation(inventory, []) == Inventory.allocation(config, root, [])
      assert Inventory.get(inventory, "flag") == "x"
    end

    test "a struct loaded from a missing file refuses resolve with the read's error",
         %{tmp_dir: root} do
      config = fixture(root)
      File.rm!(Path.join(root, @inventory))
      inventory = Inventory.load(config, root)

      assert inventory.document == nil
      assert Inventory.resolve(inventory, config, nil) == {:error, inventory.error}
      assert inventory.error =~ Path.expand(@inventory, root)
    end
  end
end
