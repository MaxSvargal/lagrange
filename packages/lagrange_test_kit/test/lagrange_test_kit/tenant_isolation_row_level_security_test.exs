defmodule LagrangeTestKit.TenantIsolationRowLevelSecurityTest do
  # Sync: shared_sandbox -- the helper alters every tenant table, locking it for every test until the sandbox rolls back.
  use KitTest.DataCase, async: false

  import ExUnit.CaptureIO

  alias LagrangeTestKit.TenantIsolation

  setup do
    role = "kit_rls_#{System.pid()}_#{System.unique_integer([:positive])}"

    for sql <- [
          ~s{CREATE ROLE "#{role}" NOLOGIN},
          ~s{ALTER TABLE kit_isolated_rows OWNER TO "#{role}"},
          ~s{ALTER TABLE kit_named_rows OWNER TO "#{role}"},
          ~s{SET LOCAL ROLE "#{role}"}
        ],
        do: KitTest.Repo.query!(sql)

    :ok
  end

  @tag subject: "testing/FR-304/S3"
  test "the helper runs with row-level security on every tenant table, and a raw-SQL leak still fails" do
    {error, skipped} =
      with_io(fn ->
        assert_raise ExUnit.AssertionError, fn ->
          TenantIsolation.assert_isolated([KitTest.RawLeaking])
        end
      end)

    assert skipped == ""

    assert error.message =~ "KitTest.RawLeaky :everything (read)"
    refute error.message =~ "KitTest.RawLeaky :read "

    assert_received {:row_level_security, true, true}
    refute_received {:row_level_security, false, _forced}
  end

  @tag scenario: "testing/FR-304/S4"
  @tag config: [
         lagrange_test_kit: [
           {TenantIsolation, policy: "tenant_isolation", setting: "kit.tenant"}
         ]
       ]
  test "the product's own policy name finds its tables, and a read that loses the tenant fails" do
    {error, skipped} =
      with_io(fn ->
        assert_raise ExUnit.AssertionError, fn ->
          TenantIsolation.assert_isolated([KitTest.NamedLeaking])
        end
      end)

    assert skipped == ""
    assert error.message =~ "KitTest.NamedLeaky :everything (read)"
    refute error.message =~ "KitTest.NamedLeaky :read "

    assert_received {:row_level_security, true, true}
    refute_received {:row_level_security, false, _forced}
  end
end
