defmodule Mix.Tasks.LagrangeTestKit.InventoryTest do
  @moduledoc """
  `testing/FR-1268`: the inventory lists each declaration fact with the
  law that covers it or its `custom` reason, counts them per resource, and
  fails on an uncovered fact only under `inventory: :gate`.
  """
  # protects: testing/FR-1268
  # Sync: node_cwd -- each case runs the task inside a fixture umbrella, which changes the working directory.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Mix.Tasks.LagrangeTestKit.Inventory

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    name = "InventoryFixture#{System.unique_integer([:positive])}"

    for {path, body} <- %{
          "mix.exs" =>
            "defmodule #{name}.MixProject do\n  use Mix.Project\n  def project, do: [apps_path: \"apps\", deps: []]\nend\n",
          "apps/shop/mix.exs" =>
            "defmodule #{name}.Shop.MixProject do\n  use Mix.Project\n  def project, do: [app: :shop, version: \"0.1.0\"]\nend\n"
        } do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), body)
    end

    with_config(:shop, ash_domains: [KitTest.Ledger])
  end

  @tag scenario: "testing/FR-1268/S1"
  @tag subject: "testing/FR-1268/S1/an-uncovered-fact-is-reported"
  test "an identity no law covers is listed uncovered and the task passes", %{tmp_dir: dir} do
    output = capture_io(fn -> in_umbrella(dir, fn -> Inventory.run([]) end) end)

    assert output =~ "KitTest.Entry: 3 facts, 2 covered, 0 custom"
    assert output =~ "identity :by_code  uncovered"

    assert output =~
             "action :create  KitTest.Entry/actions_read_back  testing/FR-1267  mutant: " <>
               inspect("drop the create action's accept list")

    assert output =~ "inventory: 3 facts, 2 covered, 0 custom, 1 uncovered"
  end

  @tag scenario: "testing/FR-1268/S2"
  @tag subject: "testing/FR-1268/S2/a-custom-reason-covers-a-fact"
  test "a custom reason in the kit's escape list covers the identity", %{tmp_dir: dir} do
    Process.put({KitTest.ActionsKit, :custom}, [
      {:identity, :by_code, "checked by the provider's import"}
    ])

    output = capture_io(fn -> in_umbrella(dir, fn -> Inventory.run([]) end) end)

    assert output =~ "KitTest.Entry: 3 facts, 2 covered, 1 custom"
    assert output =~ "identity :by_code  custom: checked by the provider's import"
    assert output =~ "inventory: 3 facts, 2 covered, 1 custom, 0 uncovered"

    with_config(:lagrange_test_kit, inventory: :gate)
    assert capture_io(fn -> in_umbrella(dir, fn -> Inventory.run([]) end) end) =~ "0 uncovered"
  end

  @tag scenario: "testing/FR-1268/S3"
  @tag subject: "testing/FR-1268/S3/the-gate-mode-fails"
  test "under inventory: :gate an uncovered fact fails naming the resource and the identity",
       %{tmp_dir: dir} do
    with_config(:lagrange_test_kit, inventory: :gate)

    error =
      assert_raise Mix.Error, fn ->
        capture_io(fn -> in_umbrella(dir, fn -> Inventory.run([]) end) end)
      end

    assert error.message =~ "1 uncovered"
    assert error.message =~ "KitTest.Entry identity :by_code"
  end

  defp in_umbrella(dir, fun),
    do: Mix.Project.in_project(:inventory_fixture, dir, fn _ -> fun.() end)
end
