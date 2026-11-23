defmodule LagrangeTestKit.TenantRequiredTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias LagrangeTestKit.TenantIsolation

  @tag scenario: "testing/FR-1086/S1"
  test "a read that bypasses the tenant fails, naming the resource and the read" do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        TenantIsolation.assert_tenant_required([KitTest.Leaking])
      end

    assert error.message =~ "KitTest.Leaky :everything: returned {:ok, []}"
    refute error.message =~ "KitTest.Leaky :read:"
  end

  @tag scenario: "testing/FR-1086/S2"
  test "every kind of read is tried without a tenant" do
    capture_io(fn ->
      send(self(), TenantIsolation.assert_tenant_required([KitTest.TenantReads]))
    end)

    assert_received %{checked: checked, skipped: []}

    assert Enum.sort(for {KitTest.Numbered, read} <- checked, do: read) ==
             [:by_number, :count, :exists, :get, :read]
  end

  @tag scenario: "testing/FR-1086/S3"
  test "a global resource is listed by name, not failed" do
    output =
      capture_io(fn ->
        send(self(), TenantIsolation.assert_tenant_required([KitTest.TenantReads]))
      end)

    assert_received %{checked: checked, global: [KitTest.Shared]}
    refute Enum.any?(checked, &match?({KitTest.Shared, _}, &1))
    assert output =~ "tenant required: KitTest.Shared is global, readable without a tenant"
  end
end
