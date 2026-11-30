defmodule Mix.Tasks.LagrangeTestKit.InventoryTest do
  # protects: the inventory names each declaration fact's checker, its custom reason or no checker, counts them per resource, and fails only in gate mode
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Mix.Tasks.LagrangeTestKit.Inventory

  @tag scenario: "testing/FR-1268/S1"
  test "an identity no checker covers is listed and the task passes" do
    out = capture_io(fn -> assert :ok = Inventory.run(["--domain", "KitTest.Inventoried"]) end)

    assert out =~ "KitTest.Inventoried.Code: 2 facts, 1 covered, 0 custom"
    assert out =~ "identity :by_code: no checker"

    assert out =~
             "action :read: KitTest.InventoryKit#acts (testing/FR-1268), mutant {:remove_action, :read}"
  end

  @tag scenario: "testing/FR-1268/S2"
  test "a custom reason covers the identity and counts once" do
    out = capture_io(fn -> Inventory.run(["--domain", "KitTest.Customized"]) end)

    assert out =~ "KitTest.Customized.Code: 2 facts, 1 covered, 1 custom"
    assert out =~ "identity :by_code: custom: checked by the provider's import"
    refute out =~ "no checker"
  end

  @tag scenario: "testing/FR-1268/S3"
  test "in gate mode an uncovered fact fails the task, naming the resource and the identity" do
    LagrangeTestKit.Config.with_config(:lagrange_test_kit, inventory: :gate)

    error =
      assert_raise Mix.Error, fn ->
        capture_io(fn -> Inventory.run(["--domain", "KitTest.Inventoried"]) end)
      end

    assert error.message =~ "KitTest.Inventoried.Code identity :by_code"

    capture_io(fn -> assert :ok = Inventory.run(["--domain", "KitTest.Customized"]) end)
  end
end
