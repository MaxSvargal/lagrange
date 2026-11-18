defmodule LagrangeHost.ProductListsTenantsTest do
  @moduledoc "`deployment/FR-333`: a product that lists its own tenants runs the host play and its tenant play."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)
  @tenants "ops/ansible/inventory/group_vars/all/tenants.yml"

  defp declare(fixture, root, tenants) do
    File.cp_r!(Path.join(@fixtures, fixture), root)
    path = Path.join(root, @tenants)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, tenants)
    LagrangeHost.load(root)
  end

  @tag scenario: "deployment/FR-333/S1"
  test "a product listing itself as a tenant plans both plays, the host's first",
       %{tmp_dir: root} do
    config = declare("demo", root, "lagrange_tenants:\n  - {name: demo, index: 0}\n")

    assert {:ok, [:host, :tenant]} = LagrangeHost.Inventory.plays(config, root)
  end

  @tag scenario: "deployment/FR-333/S1"
  test "a host repo listing tenants still plans the host play alone" do
    root = Path.join(@fixtures, "host")

    assert {:ok, [:host]} = LagrangeHost.Inventory.plays(LagrangeHost.load(root), root)
  end
end
