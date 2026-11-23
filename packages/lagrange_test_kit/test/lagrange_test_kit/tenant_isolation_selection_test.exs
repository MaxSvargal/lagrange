defmodule LagrangeTestKit.TenantIsolationSelectionTest do
  @moduledoc "`testing/FR-296`: what the isolation helper selects, and that an empty proof fails."
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias LagrangeTestKit.TenantIsolation

  @tag scenario: "testing/FR-296/S3"
  @tag subject: "testing/FR-296/S3/attribute-multitenancy-is-proven"
  test "attribute multitenancy without the section is proven, and a lost filter fails" do
    result = TenantIsolation.assert_isolated([KitTest.AttributeTenants])

    for resource <- [KitTest.Order, KitTest.Invoice], action <- [:read, :update, :destroy] do
      assert {resource, action} in result.checked
    end

    assert {KitTest.Order, :by_number} in result.checked

    error = failure(fn -> TenantIsolation.assert_isolated([KitTest.AttributeLeaking]) end)
    assert error.message =~ "KitTest.LeakyOrder :everything (read)"
    refute error.message =~ "KitTest.LeakyOrder :read "
  end

  @tag scenario: "testing/FR-296/S4"
  @tag subject: "testing/FR-296/S4/a-proof-over-nothing-fails"
  test "a proof over nothing fails, naming the domain or each skipped resource" do
    none = failure(fn -> TenantIsolation.assert_isolated([KitTest.NoTenants]) end)
    assert none.message =~ "KitTest.NoTenants"

    skipped = failure(fn -> TenantIsolation.assert_isolated([KitTest.ReadOnlyTenants]) end)
    assert skipped.message =~ "KitTest.Snapshot: no create action to seed a row with"
  end

  @tag scenario: "testing/FR-296/S5"
  @tag subject: "testing/FR-296/S5/named-resources"
  test "named resources are proven and no other" do
    result =
      TenantIsolation.assert_isolated([KitTest.AttributeTenants], resources: [KitTest.Invoice])

    assert Enum.uniq(for {resource, _action} <- result.checked, do: resource) ==
             [KitTest.Invoice]
  end

  defp failure(fun) do
    {error, _skipped} = with_io(fn -> assert_raise ExUnit.AssertionError, fun end)
    error
  end
end
