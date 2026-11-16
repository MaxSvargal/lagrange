defmodule Lagrange.Platform.RowLevelSecurityTest do
  @moduledoc """
  The derived row-level security policies, the switch, the transaction-local
  tenant and the system path (`platform/FR-078`), and the policy coverage
  check (`testing/FR-304`).
  """
  # Sync: app_env, shared_sandbox -- it sets the row-level security switch, and enforcing alters every tenant table, locking it for every test until the sandbox rolls back.
  use Lagrange.Platform.DataCase, async: false

  alias Lagrange.Platform.RowLevelSecurity
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Platform.TestSupport.Notes
  alias Lagrange.Platform.TestRepo
  alias Lagrange.Tenancy.ExportDownload
  alias Lagrange.Tenancy.ExportRun
  alias LagrangeTestKit.RowLevelSecurity, as: Enforce

  @migrations Path.wildcard(Path.expand("../../../*/priv/repo/migrations/*.exs", __DIR__)) ++
                Path.wildcard(Path.expand("../support/migrations/*.exs", __DIR__))

  @other_packages_policies for(
                             path <-
                               Path.wildcard(
                                 Path.expand(
                                   "../../../{lagrange_engine,lagrange_model_access,lagrange_observability}/priv/repo/migrations/*.exs",
                                   __DIR__
                                 )
                               ),
                             [_, table] <-
                               Regex.scan(
                                 ~r/CREATE POLICY lagrange_tenant ON "([a-z_]+)"/,
                                 File.read!(path)
                               ),
                             do: "lagrange_tenant on #{table}"
                           )
                           |> Enum.uniq()
                           |> Enum.sort()

  defp policies(repo) do
    %{rows: rows} =
      repo.query!("SELECT tablename, qual FROM pg_policies WHERE policyname = 'lagrange_tenant'")

    Map.new(rows, fn [table, qual] -> {table, qual} end)
  end

  defp note_tenants(repo) do
    %{rows: rows} = repo.query!("SELECT tenant_id::text FROM tenant_notes")
    rows |> List.flatten() |> Enum.sort()
  end

  defp no_tenant, do: TestRepo.query!("SELECT set_config('lagrange.tenant', '', true)")

  defp count(table, column, tenant_id) do
    %{rows: [[count]]} =
      TestRepo.query!(~s{SELECT count(*) FROM "#{table}" WHERE "#{column}" = $1}, [
        Ecto.UUID.dump!(tenant_id)
      ])

    count
  end

  @tag subject: "platform/FR-078/S1"
  test "every tenant resource's generated migration creates its policy on the tenant key" do
    sql = Enum.map_join(@migrations, "\n", &File.read!/1)

    for {resource, key} <- Lagrange.Tenancy.Content.resources(),
        table = AshPostgres.DataLayer.Info.table(resource),
        table != "tenant_notes" do
      assert sql =~
               ~s{CREATE POLICY lagrange_tenant ON "#{table}" AS RESTRICTIVE USING ("#{key}" = },
             "#{inspect(resource)}: no generated migration creates the policy on #{table}.#{key}"

      assert sql =~ ~s{CREATE POLICY lagrange_tenant_base ON "#{table}" USING (},
             "#{inspect(resource)}: no generated migration creates the base policy on #{table}"
    end

    assert RowLevelSecurity.tables() != []
    assert %{"tenant_export_runs" => qual} = policies(TestRepo)
    assert qual =~ "tenant_id"
    assert qual =~ "lagrange.tenant"

    # platform/FR-248: on the migrated template the platform's policy narrows.
    assert %{rows: [["RESTRICTIVE"]]} =
             TestRepo.query!(
               "SELECT permissive FROM pg_policies " <>
                 "WHERE tablename = 'tenant_export_runs' AND policyname = 'lagrange_tenant'"
             )
  end

  @tag subject: "platform/FR-078/S2"
  test "with the switch unset, each policy exists and no tenant table enforces it" do
    assert :ok = RowLevelSecurity.apply(TestRepo)

    assert RowLevelSecurity.tables() -- Map.keys(policies(TestRepo)) == []

    status = RowLevelSecurity.status(TestRepo)
    assert map_size(status) == length(RowLevelSecurity.tables())
    assert Enum.all?(status, fn {_table, on} -> on == false end)
  end

  @tag subject: "platform/FR-078/S2/switch-toggles-enforcement"
  test "the switch on enforces every policy, and off again disables all but a product's barrier" do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, row_level_security: true)
    assert :ok = RowLevelSecurity.apply(TestRepo)
    assert Enum.all?(RowLevelSecurity.status(TestRepo), fn {_table, on} -> on end)

    # A table that also carries a policy the platform does not own stays
    # enforced (`platform/FR-248/S9`); every other one is disabled.
    kept = RowLevelSecurity.kept(TestRepo)
    LagrangeTestKit.Config.with_config(:lagrange_kernel, row_level_security: false)
    assert :ok = RowLevelSecurity.apply(TestRepo)
    assert Enum.all?(RowLevelSecurity.status(TestRepo), fn {table, on} -> on == table in kept end)
  end

  @tag subject: "platform/FR-078/S2/skips-tables-the-repo-lacks"
  test "the switch skips a tenant table the repo's migrations did not create" do
    TestRepo.query!(~s{ALTER TABLE "tenant_export_runs" RENAME TO "rls_unmigrated_probe"})

    assert "tenant_export_runs" in RowLevelSecurity.tables()
    refute "tenant_export_runs" in RowLevelSecurity.tables(TestRepo)

    LagrangeTestKit.Config.with_config(:lagrange_kernel, row_level_security: true)
    assert :ok = RowLevelSecurity.apply(TestRepo)
    assert Enum.all?(RowLevelSecurity.status(TestRepo), fn {_table, on} -> on end)

    LagrangeTestKit.Config.with_config(:lagrange_kernel, row_level_security: false)
    assert :ok = RowLevelSecurity.apply(TestRepo)
    assert RowLevelSecurity.coverage(TestRepo).missing == []
  end

  @tag subject: "testing/FR-304/S1/names-unmigrated-tables"
  test "the coverage check names a declared tenant table no migration created" do
    TestRepo.query!(~s{DROP TABLE "tenant_export_downloads"})

    assert %{missing: [], unmigrated: ["tenant_export_downloads"]} =
             RowLevelSecurity.coverage(TestRepo)

    refute Map.has_key?(RowLevelSecurity.status(TestRepo), "tenant_export_downloads")
  end

  describe "with row-level security on" do
    setup do
      {a, scope_a} = Generators.Tenancy.tenant_with_scope()
      {b, scope_b} = Generators.Tenancy.tenant_with_scope()
      {:ok, _} = Notes.create_note("a-only", scope: scope_a)
      {:ok, _} = Notes.create_note("b-only", scope: scope_b)
      %{a: a, b: b, scope_a: scope_a, scope_b: scope_b}
    end

    @tag subject: "platform/FR-078/S3"
    test "a raw query in tenant A's transaction does not see tenant B's row", ctx do
      Enforce.enforced(TestRepo, RowLevelSecurity.tables(), fn ->
        assert {:ok, seen} =
                 TestRepo.with_tenant(ctx.a, fn ->
                   %{rows: rows} =
                     TestRepo.query!("SELECT body FROM tenant_notes WHERE tenant_id = $1::uuid", [
                       Ecto.UUID.dump!(ctx.b.id)
                     ])

                   {rows, note_tenants(TestRepo)}
                 end)

        assert seen == {[], [ctx.a.id]}
      end)
    end

    @tag subject: "platform/FR-078/S3/ash-read-and-write"
    test "an Ash read and write in A's scope reach only A's rows, and B's row stays", ctx do
      Enforce.enforced(TestRepo, RowLevelSecurity.tables(), fn ->
        assert {:ok, {:ok, [%{body: "a-only"}]}} =
                 TestRepo.transaction(fn -> Notes.list_notes(scope: ctx.scope_a) end)

        assert {:ok, _} = Notes.create_note("a-again", scope: ctx.scope_a)

        assert {:ok, {:ok, [%{body: "b-only"}]}} =
                 TestRepo.transaction(fn -> Notes.list_notes(scope: ctx.scope_b) end)

        assert_raise Postgrex.Error, ~r/row-level security/, fn ->
          TestRepo.with_tenant(ctx.a, fn ->
            TestRepo.query!(
              "INSERT INTO tenant_notes (id, tenant_id, body, inserted_at) " <>
                "VALUES (uuid_generate_v7(), $1::uuid, 'forged', now())",
              [Ecto.UUID.dump!(ctx.b.id)]
            )
          end)
        end
      end)

      RowLevelSecurity.disable(TestRepo)
      assert note_tenants(TestRepo) == Enum.sort([ctx.a.id, ctx.a.id, ctx.b.id])
    end

    @tag subject: "platform/FR-078/S3/no-tenant-admits-nothing"
    test "with no tenant set, a tenant table admits no row", ctx do
      TestRepo.query!("SELECT set_config('lagrange.tenant', '', true)")

      Enforce.enforced(TestRepo, RowLevelSecurity.tables(), fn ->
        assert note_tenants(TestRepo) == []
        assert {:ok, []} = Notes.list_notes(scope: ctx.scope_a)
      end)
    end

    @tag subject: "platform/FR-078/S5"
    test "the purge on the system role removes the offboarded tenant's rows and no other's",
         ctx do
      TestRepo.query!("CREATE TABLE sandbox_availability_backfill (owner_ref text)")
      {user, _password} = Generators.Accounts.confirmed_user()
      Generators.Accounts.membership(user, ctx.a)
      Generators.Accounts.membership(user, ctx.b)

      assert {count("memberships", "tenant_id", ctx.a.id),
              count("memberships", "tenant_id", ctx.b.id)} == {1, 1}

      Enforce.enforced(TestRepo, RowLevelSecurity.tables(), fn ->
        assert {:ok, %{"memberships" => 0}} = Lagrange.Tenancy.Purge.run(ctx.a.id)
      end)

      RowLevelSecurity.disable(TestRepo)

      assert count("memberships", "tenant_id", ctx.a.id) == 1

      Enforce.bypassing(TestRepo, RowLevelSecurity.tables(), fn ->
        assert {:ok, %{"memberships" => 1}} = Lagrange.Tenancy.Purge.run(ctx.a.id)
      end)

      assert {count("memberships", "tenant_id", ctx.a.id),
              count("memberships", "tenant_id", ctx.b.id)} == {0, 1}
    end

    @tag subject: "platform/FR-078/S5/export-reads-on-system-repo"
    test "the export reads its records on the system repo and writes them through the platform repo" do
      LagrangeTestKit.Config.with_config(:lagrange_resource, system_repo: SystemRepo)

      for resource <- [ExportRun, ExportDownload] do
        assert {AshPostgres.DataLayer.Info.repo(resource, :read),
                AshPostgres.DataLayer.Info.repo(resource, :mutate)} == {SystemRepo, TestRepo}
      end
    end

    @tag subject: "platform/FR-078/S5/export-writes-per-tenant"
    test "the export's records are written for their own tenant, and read across tenants on the system role",
         ctx do
      run =
        Enforce.enforced(TestRepo, RowLevelSecurity.tables(), fn ->
          no_tenant()

          run =
            Ash.create!(ExportRun, %{tenant_id: ctx.a.id}, action: :request, authorize?: false)

          no_tenant()
          run = Ash.update!(run, %{}, action: :start, authorize?: false)
          no_tenant()

          run =
            Ash.update!(run, %{table: "memberships", count: 0},
              action: :record_part,
              authorize?: false
            )

          no_tenant()

          Ash.create!(ExportDownload, %{export_id: run.id, tenant_id: ctx.a.id},
            action: :record,
            authorize?: false
          )

          no_tenant()
          assert {:ok, []} = Ash.read(ExportRun, authorize?: false)
          run
        end)

      RowLevelSecurity.disable(TestRepo)

      assert {count("tenant_export_runs", "tenant_id", ctx.a.id),
              count("tenant_export_downloads", "tenant_id", ctx.a.id)} == {1, 1}

      Enforce.bypassing(TestRepo, RowLevelSecurity.tables(), fn ->
        assert %{state: :running, done: ["memberships"]} =
                 Ash.get!(ExportRun, run.id, authorize?: false)

        assert [%{id: id}] =
                 ExportRun
                 |> Ash.Query.for_read(:in_flight, %{tenant_id: ctx.a.id})
                 |> Ash.read!(authorize?: false)

        assert id == run.id

        assert {:error, %Ash.Error.Invalid{}} =
                 Ash.create(ExportRun, %{tenant_id: ctx.a.id},
                   action: :request,
                   authorize?: false
                 )

        assert [%{export_id: ^id}] = Ash.read!(ExportDownload, authorize?: false)
      end)
    end
  end

  describe "the policy coverage check" do
    @tag subject: "Lagrange.Platform.RowLevelSecurity.coverage/1/passes-on-migrated-schema"
    test "passes on the migrated schema" do
      assert RowLevelSecurity.coverage(TestRepo) == %{
               missing: [],
               orphans: @other_packages_policies,
               unmigrated: []
             }
    end

    @tag subject: "testing/FR-304/S1"
    test "a tenant table without its policy fails, naming the table" do
      TestRepo.query!(~s{DROP POLICY lagrange_tenant ON "tenant_export_runs"})

      assert %{
               missing: ["tenant_export_runs"],
               orphans: @other_packages_policies,
               unmigrated: []
             } == RowLevelSecurity.coverage(TestRepo)
    end

    @tag subject: "testing/FR-304/S2"
    test "a policy on a table no resource declares fails, naming the policy" do
      TestRepo.query!("CREATE TABLE rls_orphan_probe (tenant_id uuid)")

      {create, _drop} =
        Lagrange.Resource.RowLevelSecurity.statements("rls_orphan_probe", :tenant_id, :uuid)

      TestRepo.query!(create)

      assert %{missing: [], orphans: orphans} = RowLevelSecurity.coverage(TestRepo)
      assert orphans -- @other_packages_policies == ["lagrange_tenant on rls_orphan_probe"]
    end

    @tag subject: "testing/FR-304/S3"
    test "the enforcing helper turns row-level security on for every tenant table for its run" do
      {_a, scope_a} = Generators.Tenancy.tenant_with_scope()
      {_b, scope_b} = Generators.Tenancy.tenant_with_scope()
      {:ok, _} = Notes.create_note("b-only", scope: scope_b)

      Enforce.enforced(TestRepo, RowLevelSecurity.tables(), fn ->
        assert Enum.all?(RowLevelSecurity.status(TestRepo), fn {_table, on} -> on end)

        assert {:ok, []} =
                 TestRepo.with_tenant(scope_a.tenant, fn ->
                   %{rows: rows} = TestRepo.query!("SELECT body FROM tenant_notes")
                   rows
                 end)
      end)
    end
  end

  describe "the transaction-local tenant" do
    setup do
      pid =
        start_supervised!({TestRepo, name: nil, pool: DBConnection.ConnectionPool, pool_size: 1})

      TestRepo.put_dynamic_repo(pid)
      %{tenant: Ecto.UUID.generate()}
    end

    @tag subject: "platform/FR-078/S4"
    test "the next checkout of the same connection reads no tenant", %{tenant: tenant} do
      setting = "SELECT NULLIF(current_setting('lagrange.tenant', true), ''), pg_backend_pid()"

      assert {:ok, %{rows: [[^tenant, backend]]}} =
               TestRepo.with_tenant(tenant, fn -> TestRepo.query!(setting) end)

      assert %{rows: [[nil, ^backend]]} = TestRepo.query!(setting)
    end

    @tag subject: "platform/FR-078/S4/rolled-back-transaction"
    test "a rolled-back transaction leaves no tenant either", %{tenant: tenant} do
      setting = "SELECT NULLIF(current_setting('lagrange.tenant', true), '')"

      assert {:error, :rolled_back} =
               TestRepo.with_tenant(tenant, fn -> TestRepo.rollback(:rolled_back) end)

      assert %{rows: [[nil]]} = TestRepo.query!(setting)
    end
  end
end
