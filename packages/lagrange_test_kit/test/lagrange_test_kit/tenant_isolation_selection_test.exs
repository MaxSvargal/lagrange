defmodule LagrangeTestKit.TenantIsolationSelectionTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias LagrangeTestKit.TenantIsolation

  @attributed [KitTest.AttributeKept, KitTest.AttributeShared, KitTest.AttributeNumbered]

  @tag scenario: "testing/FR-296/S3"
  test "attribute multitenancy without the section is proven, and a lost tenant filter fails" do
    for resource <- @attributed do
      assert Ash.Resource.Info.multitenancy_strategy(resource) == :attribute
      assert Spark.Dsl.Extension.get_opt(resource, [:tenant_isolation], :isolated?, nil) == nil
    end

    assert Ash.Resource.Info.multitenancy_global?(KitTest.AttributeShared)

    assert %{arguments: [%{name: :number, allow_nil?: false}]} =
             Ash.Resource.Info.action(KitTest.AttributeNumbered, :by_number)

    capture_io(fn -> send(self(), TenantIsolation.assert_isolated([KitTest.Attributed])) end)

    assert_received %{checked: checked}

    for resource <- @attributed,
        action <- [:read, :update, :destroy],
        do: assert({resource, action} in checked)

    error =
      assert_raise ExUnit.AssertionError, fn ->
        TenantIsolation.assert_isolated([KitTest.AttributeLeaking])
      end

    assert error.message =~ "KitTest.AttributeLeaky :everything (read)"
    refute error.message =~ "KitTest.AttributeLeaky :read "
  end

  @tag scenario: "testing/FR-296/S4"
  test "a proof over nothing fails, naming the domain or each skipped resource" do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        TenantIsolation.assert_isolated([KitTest.Untenanted])
      end

    assert error.message =~ "no action was checked in [KitTest.Untenanted]"

    error =
      assert_raise ExUnit.AssertionError, fn ->
        capture_io(fn ->
          TenantIsolation.assert_isolated([KitTest.Isolated],
            resources: [KitTest.Unseedable, KitTest.Ungenerable]
          )
        end)
      end

    assert error.message =~ "no action was checked"
    assert error.message =~ "KitTest.Unseedable"
    assert error.message =~ "could not seed a row through :create"
    assert error.message =~ "KitTest.Ungenerable"
    assert error.message =~ "cannot generate input for :create"
  end

  @tag scenario: "testing/FR-296/S5"
  test "named resources are proven in place of the domains" do
    capture_io(fn ->
      send(
        self(),
        TenantIsolation.assert_isolated([KitTest.Attributed], resources: [KitTest.AttributeKept])
      )
    end)

    assert_received %{checked: checked}
    assert {KitTest.AttributeKept, :read} in checked
    assert Enum.all?(checked, &match?({KitTest.AttributeKept, _}, &1))
  end
end
