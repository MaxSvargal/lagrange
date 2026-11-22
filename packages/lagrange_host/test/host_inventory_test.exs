defmodule LagrangeHost.HostInventoryTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp product(root, inventory) do
    write(root, "ops/host.exs", inspect(%{release: "demo"}))
    write(root, "ops/ansible/inventory/hosts.yml", inventory)
    write(root, "ops/ansible/tools.pin", "ANSIBLE_CORE=2.18.6\n")
    write(root, "ops/ansible/site.yml", "- hosts: all\n  tasks: []\n")
    LagrangeHost.load(root)
  end

  defp write(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  @one """
  all:
    hosts:
      box:
        ansible_host: 10.0.0.1
        ansible_user: max
    children:
      platform:
        hosts:
          box:
  """

  @two """
  all:
    hosts:
      one:
        ansible_host: 10.0.0.1
        ansible_user: max
      two:
        ansible_host: 10.0.0.2
    children:
      platform:
        hosts:
          one:
          two:
  """

  describe "deployment/FR-079: the host comes from the inventory" do
    test "the only platform host is taken", %{tmp_dir: root} do
      config = product(root, @one)

      assert {:ok, %{name: "box", ssh: "max@10.0.0.1"}} =
               LagrangeHost.Inventory.resolve(config, root)
    end

    test "two platform hosts are refused with their names, and --host picks one", %{tmp_dir: root} do
      config = product(root, @two)

      assert {:error, message} = LagrangeHost.Inventory.resolve(config, root)
      assert message =~ "one, two"
      assert message =~ "--host"

      assert {:ok, %{name: "two", ssh: "10.0.0.2"}} =
               LagrangeHost.Inventory.resolve(config, root, "two")

      assert {:error, unknown} = LagrangeHost.Inventory.resolve(config, root, "three")
      assert unknown =~ "no host three"
    end

    test "an unreadable inventory is refused naming the file", %{tmp_dir: root} do
      config = product(root, "all: [unclosed")

      assert {:error, message} = LagrangeHost.Inventory.resolve(config, root)
      assert message =~ "hosts.yml"

      File.rm!(Path.join(root, "ops/ansible/inventory/hosts.yml"))
      assert {:error, missing} = LagrangeHost.Inventory.resolve(config, root)
      assert missing =~ "hosts.yml"
    end

    test "a host with no address is refused rather than guessed", %{tmp_dir: root} do
      config =
        product(root, "all:\n  hosts:\n    box:\n      ansible_user: max\n")

      assert {:error, message} = LagrangeHost.Inventory.resolve(config, root)
      assert message =~ "box has no ansible_host"
    end
  end

  describe "deployment/FR-079/S1: the pinned tools are installed once" do
    test "a second run with the same requirements installs nothing", %{tmp_dir: root} do
      config = product(root, @one)
      write(root, "ops/ansible/requirements.yml", "collections: []\n")
      counter = :counters.new(1, [])

      install = fn _args ->
        :counters.add(counter, 1, 1)
        0
      end

      assert :installed = LagrangeHost.Tools.ensure(config, root, install: install)
      assert :current = LagrangeHost.Tools.ensure(config, root, install: install)
      assert :counters.get(counter, 1) == 1

      write(root, "ops/ansible/requirements.yml", "collections: [{name: a.b}]\n")
      assert :installed = LagrangeHost.Tools.ensure(config, root, install: install)
      assert :counters.get(counter, 1) == 2
    end

    test "the converge reads the product's collections, then the package's", %{tmp_dir: root} do
      config = product(root, @one)

      {_exe, _args, opts} = LagrangeHost.converge(config, root)

      own = Path.join(root, "ops/ansible/.collections")
      package = Path.join(LagrangeHost.ansible_dir(), ".collections")
      assert {"ANSIBLE_COLLECTIONS_PATH", "#{own}:#{package}"} in opts[:env]
    end

    test "a failed install is not stamped", %{tmp_dir: root} do
      config = product(root, @one)
      write(root, "ops/ansible/requirements.yml", "collections: []\n")

      assert_raise RuntimeError, ~r/ansible-galaxy exited 3/, fn ->
        LagrangeHost.Tools.ensure(config, root, install: fn _ -> 3 end)
      end

      assert :installed = LagrangeHost.Tools.ensure(config, root, install: fn _ -> 0 end)
    end

    test "an install a reset download fails twice is tried a third time", %{tmp_dir: root} do
      config = product(root, @one)
      write(root, "ops/ansible/requirements.yml", "collections: []\n")
      counter = :counters.new(1, [])

      install = fn _args ->
        :counters.add(counter, 1, 1)
        if :counters.get(counter, 1) < 3, do: 1, else: 0
      end

      assert :installed = LagrangeHost.Tools.ensure(config, root, install: install)
      assert :counters.get(counter, 1) == 3
    end

    test "concurrent installs each write their own tree", %{tmp_dir: root} do
      config = product(root, @one)
      write(root, "ops/ansible/requirements.yml", "collections: []\n")

      install = fn args ->
        dir = Enum.at(args, Enum.find_index(args, &(&1 == "-p")) + 1)
        File.mkdir!(dir)
        Process.sleep(50)
        File.write!(Path.join(dir, "a"), "")
        0
      end

      results =
        1..4
        |> Enum.map(fn _ ->
          Task.async(fn -> LagrangeHost.Tools.ensure(config, root, install: install) end)
        end)
        |> Task.await_many()

      assert Enum.all?(results, &(&1 == :installed))
      assert File.regular?(Path.join(root, "ops/ansible/.collections/a"))
      assert :current = LagrangeHost.Tools.ensure(config, root, install: install)
    end
  end
end
