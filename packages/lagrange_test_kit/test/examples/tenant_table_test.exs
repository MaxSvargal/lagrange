defmodule KitTest.Examples.TenantTableTest do
  use KitTest.DataCase, async: true

  alias LagrangeTestKit.Database

  test "the declared tenant table is the one the kit deletes a tenant from" do
    LagrangeTestKit.Config.with_config(:lagrange_test_kit, [
      {Database, [tenant_table: "kit_companies"]}
    ])

    assert Database.tenant_table() == "kit_companies"
  end

  @tag scenario: "testing/FR-2190/S2"
  test "testing/FR-2190: without a declaration the tenant table is tenants" do
    assert Database.tenant_table() == "tenants"
  end
end
