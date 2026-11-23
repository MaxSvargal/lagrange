defmodule LagrangeTestKit.RowLevelSecurityForcedTest do
  # Sync: shared_sandbox -- the setup alters and re-owns a tenant table, locking it for every test until the sandbox rolls back.
  use KitTest.DataCase, async: false

  import ExUnit.CaptureIO

  alias LagrangeTestKit.TenantIsolation

  setup tags do
    suffix = "#{System.pid()}_#{System.unique_integer([:positive])}"
    owner = "kit_owner_#{suffix}"
    runner = "kit_runner_#{suffix}"

    for sql <- [
          ~s{CREATE ROLE "#{owner}" NOLOGIN},
          ~s{CREATE ROLE "#{runner}" NOLOGIN},
          ~s{ALTER TABLE kit_isolated_rows #{tags.row_level_security}},
          ~s{ALTER TABLE kit_isolated_rows OWNER TO "#{owner}"},
          ~s{GRANT SELECT, INSERT, UPDATE, DELETE ON kit_isolated_rows TO "#{runner}"},
          ~s{SET LOCAL ROLE "#{runner}"}
        ],
        do: KitTest.Repo.query!(sql)

    :ok
  end

  @tag scenario: "testing/FR-304/S5"
  @tag row_level_security: "ENABLE ROW LEVEL SECURITY, FORCE ROW LEVEL SECURITY"
  test "a role that neither owns nor bypasses forced row-level security proves the domain without altering it" do
    {result, skipped} =
      with_io(fn -> TenantIsolation.assert_isolated([KitTest.ForcedKeeping]) end)

    assert skipped == ""
    assert {KitTest.ForcedKept, :read} in result.checked
    assert {KitTest.ForcedKept, :update} in result.checked
    assert {KitTest.ForcedKept, :destroy} in result.checked
  end

  @tag scenario: "testing/FR-304/S6"
  @tag row_level_security: "ENABLE ROW LEVEL SECURITY"
  test "a table neither owned nor forced fails before any proof, naming both remedies" do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        TenantIsolation.assert_isolated([KitTest.RawLeaking])
      end

    assert error.message =~ "kit_isolated_rows"
    assert error.message =~ "FORCE ROW LEVEL SECURITY"
    assert error.message =~ "owner_role:"
    refute_received {:row_level_security, _enabled, _forced}
  end
end
