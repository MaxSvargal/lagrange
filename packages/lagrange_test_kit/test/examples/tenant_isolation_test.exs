defmodule KitTest.Examples.TenantIsolationTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias LagrangeTestKit.TenantIsolation

  @tag subject: "testing/FR-296/S1"
  test "a read that loses the tenant fails, naming the resource and the action" do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        TenantIsolation.assert_isolated([KitTest.Leaking])
      end

    assert error.message =~ "KitTest.Leaky :everything (read)"
    refute error.message =~ "KitTest.Leaky :read "
  end

  @tag subject: "testing/FR-296/S2"
  test "a domain whose isolated resources keep the tenant passes and lists what it skipped" do
    output =
      capture_io(fn -> send(self(), TenantIsolation.assert_isolated([KitTest.Isolated])) end)

    assert_received %{checked: checked, skipped: skipped}

    assert Enum.sort(checked) == [
             {KitTest.Kept, :destroy},
             {KitTest.Kept, :read},
             {KitTest.Kept, :update}
           ]

    assert %{KitTest.Unseedable => unseedable, KitTest.Ungenerable => ungenerable} =
             Map.new(skipped)

    assert unseedable =~ "could not seed a row through :create"
    assert ungenerable =~ "cannot generate input for :create"
    assert output =~ "tenant isolation: skipped KitTest.Unseedable: could not seed"
    assert output =~ "tenant isolation: skipped KitTest.Ungenerable: cannot generate input"
  end
end
