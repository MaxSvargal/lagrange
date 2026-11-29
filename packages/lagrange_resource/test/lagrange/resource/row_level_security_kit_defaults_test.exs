defmodule Lagrange.Resource.RowLevelSecurityKitDefaultsTest do
  use ExUnit.Case, async: true

  alias Lagrange.Resource.RowLevelSecurity

  @tag subject: "testing/FR-304/kit-defaults-match-the-resource-layer"
  test "the test kit's default policy and setting are the resource layer's" do
    LagrangeTestKit.Config.without_config(:lagrange_test_kit, [LagrangeTestKit.TenantIsolation])

    assert %{policy: policy, setting: setting} = LagrangeTestKit.TenantIsolation.settings()
    assert {policy, setting} == {RowLevelSecurity.policy(), RowLevelSecurity.setting()}
  end
end
