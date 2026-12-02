defmodule LagrangeTestKit.RowLevelSecurityForcedTest do
  # Sync: shared_sandbox -- the setup alters and re-owns a tenant table, locking it for every test until the sandbox rolls back.
  use KitTest.DataCase,
    async: false,
    reason: "re-owns a tenant table, locking it for every test until the sandbox rolls back"

  import ExUnit.CaptureIO

  alias LagrangeTestKit.TenantIsolation

  setup tags do
    suffix = "#{System.pid()}_#{System.unique_integer([:positive])}"
    owner = "kit_owner_#{suffix}"
    runner = "kit_runner_#{suffix}"

    for sql <- [
          ~s{CREATE ROLE "#{owner}" NOLOGIN},
          ~s{CREATE ROLE "#{runner}" NOLOGIN NOINHERIT},
          ~s{ALTER TABLE kit_isolated_rows #{tags.row_level_security}},
          ~s{ALTER TABLE kit_isolated_rows OWNER TO "#{owner}"},
          ~s{GRANT SELECT, INSERT, UPDATE, DELETE ON kit_isolated_rows TO "#{runner}"},
          ~s{SET LOCAL ROLE "#{runner}"}
        ],
        do: KitTest.Repo.query!(sql)

    %{owner: owner, runner: runner}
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

  @tag subject: "testing/FR-304/the-owner-role-is-the-owner-of-roles"
  @tag row_level_security: "ENABLE ROW LEVEL SECURITY"
  test "a table neither owned nor forced is altered as the owner that only roles: names", %{
    owner: owner,
    runner: runner
  } do
    for sql <- ["RESET ROLE", ~s{GRANT "#{owner}" TO "#{runner}"}, ~s{SET LOCAL ROLE "#{runner}"}],
        do: KitTest.Repo.query!(sql)

    LagrangeTestKit.Config.with_config(:lagrange_test_kit, [
      {LagrangeTestKit.Database, roles: [owner: owner, app: runner]}
    ])

    {error, skipped} =
      with_io(fn ->
        assert_raise ExUnit.AssertionError, fn ->
          TenantIsolation.assert_isolated([KitTest.RawLeaking])
        end
      end)

    assert skipped == ""
    assert error.message =~ "KitTest.RawLeaky :everything (read)"
    assert_received {:row_level_security, true, true}
    assert %{rows: [[^runner]]} = KitTest.Repo.query!("SELECT current_user")
  end
end
