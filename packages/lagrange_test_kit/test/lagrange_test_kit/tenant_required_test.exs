defmodule LagrangeTestKit.TenantRequiredTest do
  @moduledoc "`testing/FR-1086`: a tenant resource refuses every read without a tenant."
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias LagrangeTestKit.TenantIsolation

  @tag scenario: "testing/FR-1086/S1"
  @tag subject: "testing/FR-1086/S1/a-read-that-bypasses-the-tenant"
  test "a read that bypasses the tenant fails naming the resource and the read, on an empty table" do
    assert Ash.read!(KitTest.LeakyOrder, action: :everything) == []

    error =
      assert_raise ExUnit.AssertionError, fn ->
        TenantIsolation.assert_tenant_required([KitTest.AttributeLeaking])
      end

    assert error.message =~ "KitTest.LeakyOrder :everything answered without a tenant"
    refute error.message =~ "KitTest.LeakyOrder :read"
    refute error.message =~ "KitTest.Order "
  end

  @tag scenario: "testing/FR-1086/S2"
  @tag subject: "testing/FR-1086/S2/every-kind-of-read"
  test "every read action, a count, an existence check and a get are tried" do
    result = TenantIsolation.assert_tenant_required([KitTest.AttributeTenants])

    for read <- [:read, :by_number, {:count, :read}, {:exists?, :read}, {:get, :read}] do
      assert {KitTest.Order, read} in result.checked
    end

    assert {KitTest.Invoice, {:get, :read}} in result.checked
    assert result.skipped == []
  end

  @tag scenario: "testing/FR-1086/S3"
  @tag subject: "testing/FR-1086/S3/a-global-resource"
  test "a global resource is listed as readable without a tenant and does not fail" do
    result = TenantIsolation.assert_tenant_required([KitTest.AttributeTenants])

    assert result.global == [KitTest.Rate]
    refute Enum.any?(result.checked, &match?({KitTest.Rate, _read}, &1))
  end

  @tag subject: "testing/FR-1086/a-run-that-checks-no-read-fails"
  test "a run that checks no read fails, naming each read it could not run" do
    {error, printed} =
      with_io(fn ->
        assert_raise ExUnit.AssertionError, fn ->
          TenantIsolation.assert_tenant_required([KitTest.ReadOnlyTenants])
        end
      end)

    assert error.message =~ "KitTest.Snapshot: cannot generate input for :ungenerable"
    assert printed =~ "skipped KitTest.Snapshot"

    assert_raise ExUnit.AssertionError, ~r/KitTest.NoTenants/, fn ->
      TenantIsolation.assert_tenant_required([KitTest.NoTenants])
    end
  end
end
