defmodule Lagrange.Platform.TenantPolicyCompositionTest do
  @moduledoc """
  `platform/FR-248`: the derived tenant policy only narrows a product's own
  policy on the same table, and alone admits exactly the current tenant's
  rows (S7, S8); the switch off leaves a table with a product's policy
  enforced on every disable path (S9).
  """
  # Sync: app_env, shared_sandbox -- enforcing alters the table, locking it for every test until the sandbox rolls back.
  use Lagrange.Platform.DataCase, async: false

  import ExUnit.CaptureLog

  alias Lagrange.Platform.TestRepo
  alias Lagrange.Platform.TestSupport.ProductNote
  alias Lagrange.Platform.TestSupport.ProductNotes
  alias LagrangeTestKit.RowLevelSecurity, as: Enforce

  # protects: the derived policy's composition beside a product's own barrier
  @table "product_notes"

  @product_policy ~s{CREATE POLICY product_tenant ON "product_notes" } <>
                    ~s{USING ("tenant_id" = NULLIF(current_setting('app.tenant_id', true), '')::uuid) } <>
                    ~s{WITH CHECK ("tenant_id" = NULLIF(current_setting('app.tenant_id', true), '')::uuid)}

  setup do
    for %{name: name, up: up} <- AshPostgres.DataLayer.Info.custom_statements(ProductNote),
        Atom.to_string(name) =~ "lagrange_tenant",
        do: TestRepo.query!(up)

    [a, b] = [Ecto.UUID.generate(), Ecto.UUID.generate()]

    for {tenant, body} <- [{a, "a-only"}, {b, "b-only"}] do
      TestRepo.query!(
        ~s{INSERT INTO "#{@table}" (tenant_id, body) VALUES ($1::uuid, $2)},
        [Ecto.UUID.dump!(tenant), body]
      )
    end

    %{a: a, b: b}
  end

  defp visible(lagrange_tenant, app_tenant) do
    {:ok, rows} =
      TestRepo.transaction(fn ->
        TestRepo.query!("SELECT set_config('lagrange.tenant', $1, true)", [lagrange_tenant])
        TestRepo.query!("SELECT set_config('app.tenant_id', $1, true)", [app_tenant || ""])
        %{rows: rows} = TestRepo.query!(~s{SELECT tenant_id::text FROM "#{@table}" ORDER BY 1})
        List.flatten(rows)
      end)

    rows
  end

  @tag scenario: "platform/FR-248/S7"
  test "beside a product's own permissive policy, the derived policy only narrows", ctx do
    TestRepo.query!(@product_policy)

    Enforce.enforced(TestRepo, [@table], fn ->
      assert visible(ctx.a, ctx.b) == []
      assert visible(ctx.a, ctx.a) == [ctx.a]
    end)
  end

  @tag scenario: "platform/FR-248/S8"
  test "alone, the derived policy admits exactly the current tenant's rows", ctx do
    Enforce.enforced(TestRepo, [@table], fn ->
      assert visible(ctx.a, nil) == [ctx.a]
      assert visible(ctx.b, nil) == [ctx.b]
    end)
  end

  describe "the switch off" do
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    setup do
      LagrangeTestKit.Config.with_config(:lagrange_kernel,
        tenant_content_domains: [Lagrange.Platform.TestSupport.Notes, ProductNotes],
        row_level_security: false
      )

      TestRepo.query!(@product_policy)

      for table <- [@table, "tenant_notes"],
          do:
            TestRepo.query!(
              ~s{ALTER TABLE "#{table}" ENABLE ROW LEVEL SECURITY, FORCE ROW LEVEL SECURITY}
            )

      previous = Mix.shell()
      Mix.shell(Mix.Shell.Process)
      on_exit(fn -> Mix.shell(previous) end)
      :ok
    end

    defp enable_again do
      for table <- [@table, "tenant_notes"],
          do:
            TestRepo.query!(
              ~s{ALTER TABLE "#{table}" ENABLE ROW LEVEL SECURITY, FORCE ROW LEVEL SECURITY}
            )
    end

    defp flags(table) do
      %{rows: [flags]} =
        TestRepo.query!(
          "SELECT relrowsecurity, relforcerowsecurity FROM pg_class " <>
            "WHERE relnamespace = 'public'::regnamespace AND relname = $1",
          [table]
        )

      flags
    end

    defp assert_kept(log) do
      assert flags(@table) == [true, true]
      assert flags("tenant_notes") == [false, false]
      assert log =~ ~s{row-level security kept on "#{@table}"}
      refute log =~ ~s{kept on "tenant_notes"}
    end

    @tag scenario: "platform/FR-248/S9"
    test "each disable path keeps the table with a product's policy, names it, and disables the rest",
         %{tmp_dir: dir} do
      log = capture_log(fn -> Mix.Tasks.Lagrange.Rls.run(["--disable"]) end)
      assert_kept(log)
      assert_received {:mix_shell, :info, ["row-level security disabled" <> _ = disabled]}
      assert disabled =~ ~s{kept on #{@table}}

      enable_again()

      log =
        capture_log(fn ->
          Mix.Tasks.Lagrange.Migrate.run(["--quiet", "--migrations-path", dir])
        end)

      assert_kept(log)

      # The release's `migrate/0` migrates on a pool of its own, outside the
      # sandbox, then runs exactly this on its repo.
      enable_again()
      log = capture_log(fn -> assert :ok = Lagrange.Platform.RowLevelSecurity.apply(TestRepo) end)
      assert_kept(log)
    end
  end

  @tag subject: "platform/FR-248/S8/writes-keep-to-the-tenant"
  test "alone, the derived policy refuses a row written for another tenant", ctx do
    Enforce.enforced(TestRepo, [@table], fn ->
      assert_raise Postgrex.Error, ~r/row-level security/, fn ->
        TestRepo.transaction(fn ->
          TestRepo.query!("SELECT set_config('lagrange.tenant', $1, true)", [ctx.a])

          TestRepo.query!(
            ~s{INSERT INTO "#{@table}" (tenant_id, body) VALUES ($1::uuid, 'forged')},
            [Ecto.UUID.dump!(ctx.b)]
          )
        end)
      end
    end)
  end
end
