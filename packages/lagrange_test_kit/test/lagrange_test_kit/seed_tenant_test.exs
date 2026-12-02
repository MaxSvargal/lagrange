defmodule LagrangeTestKit.SeedTenantTest do
  # Sync: shared_sandbox -- the test alters the tenant table's owner and row-level security, locking it until the sandbox rolls back.
  use KitTest.DataCase,
    async: false,
    reason:
      "alters the tenant table's owner and row-level security, locking it until the sandbox rolls back"

  @table "kit_isolated_rows"

  setup do
    suffix = "#{System.pid()}_#{System.unique_integer([:positive])}"
    owner = "kit_seed_owner_#{suffix}"
    runner = "kit_seed_runner_#{suffix}"

    for sql <- [
          ~s{CREATE ROLE "#{owner}" NOLOGIN},
          ~s{CREATE ROLE "#{runner}" NOLOGIN},
          ~s{ALTER TABLE #{@table} OWNER TO "#{owner}"},
          ~s{ALTER TABLE #{@table} ENABLE ROW LEVEL SECURITY, FORCE ROW LEVEL SECURITY},
          ~s{GRANT ALL ON #{@table} TO "#{runner}"},
          ~s{SET LOCAL ROLE "#{runner}"}
        ],
        do: KitTest.Repo.query!(sql)

    :ok
  end

  defp setting do
    %{rows: [[value]]} = KitTest.Repo.query!("SELECT current_setting('lagrange.tenant', true)")
    value
  end

  defp read_as(tenant) do
    {:error, rows} =
      KitTest.Repo.transaction(fn ->
        KitTest.Repo.rollback(Ash.read!(KitTest.RawLeaky, tenant: tenant, authorize?: false))
      end)

    rows
  end

  @tag scenario: "testing/FR-1087/S1"
  @tag subject: "testing/FR-1087/S1/a-tenant-row-is-written"
  test "a tenant row is written under forced row-level security and the setting is restored" do
    {a, other} = {Ash.UUID.generate(), Ash.UUID.generate()}
    KitTest.Repo.query!("SELECT set_config('lagrange.tenant', $1, true)", [other])

    row = seed!(KitTest.RawLeaky, [title: "Pinned"], tenant: a)
    held = setting()

    assert row.tenant_id == a
    assert [%{id: id, tenant_id: ^a}] = read_as(a)
    assert id == row.id
    assert held == other
  end

  @tag scenario: "testing/FR-1087/S2"
  @tag subject: "testing/FR-1087/S2/no-tenant-is-named"
  test "a tenant row seeded with no tenant fails naming the resource and the option" do
    error = assert_raise ArgumentError, fn -> seed!(KitTest.RawLeaky, title: "Pinned") end

    assert error.message =~ "KitTest.RawLeaky"
    assert error.message =~ "tenant:"

    KitTest.Repo.query!("RESET ROLE")
    KitTest.Repo.query!("ALTER TABLE kit_isolated_rows DISABLE ROW LEVEL SECURITY")
    assert %{rows: [[0]]} = KitTest.Repo.query!("SELECT count(*) FROM kit_isolated_rows")
  end

  @tag scenario: "testing/FR-1087/S2"
  @tag subject: "testing/FR-1087/S2/an-unseeded-tenant-writes-nothing"
  test "a seed without tenant: on a table whose row-level security binds the role fails and writes nothing" do
    error = assert_raise ArgumentError, fn -> seed!(KitTest.RawLeaky, title: "Loose") end

    assert error.message =~ "KitTest.RawLeaky"
    assert error.message =~ "`tenant:`"

    KitTest.Repo.query!("RESET ROLE")
    assert %{rows: [[0]]} = KitTest.Repo.query!("SELECT count(*) FROM #{@table}")
  end
end
