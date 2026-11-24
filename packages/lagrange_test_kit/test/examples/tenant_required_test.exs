defmodule KitTest.Examples.TenantRequiredTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias LagrangeTestKit.TenantIsolation

  @tag subject: "testing/FR-1086/example"
  test "no resource of the domain is read without a tenant" do
    {result, printed} =
      with_io(fn -> TenantIsolation.assert_tenant_required([KitTest.AttributeTenants]) end)

    assert {KitTest.Order, :by_number} in result.checked
    assert result.global == [KitTest.Rate]
    assert printed =~ "KitTest.Rate is global, readable without a tenant"
  end
end
