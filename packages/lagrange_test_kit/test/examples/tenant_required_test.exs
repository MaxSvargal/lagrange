defmodule KitTest.Examples.TenantRequiredTest do
  use ExUnit.Case, async: true

  alias LagrangeTestKit.TenantIsolation

  @tag subject: "testing/FR-1086/example"
  test "no resource of the domain is read without a tenant" do
    result = TenantIsolation.assert_tenant_required([KitTest.AttributeTenants])

    assert {KitTest.Order, :by_number} in result.checked
    assert result.global == [KitTest.Rate]
  end
end
