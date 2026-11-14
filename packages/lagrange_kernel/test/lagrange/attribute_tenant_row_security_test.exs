defmodule Lagrange.Platform.AttributeTenantRowSecurityTest do
  @moduledoc """
  `platform/FR-248`: a table on attribute multitenancy with no
  `tenant_content` is one of the tables the switch enforces and the coverage
  check reads.
  """
  # Sync: app_env, shared_sandbox -- enforcing alters every tenant table, locking it for every test until the sandbox rolls back.
  use Lagrange.Platform.DataCase, async: false

  alias Lagrange.Platform.RowLevelSecurity
  alias Lagrange.Platform.TestRepo
  alias Lagrange.Platform.TestSupport.Notes
  alias Lagrange.Platform.TestSupport.ProductNote
  alias Lagrange.Platform.TestSupport.ProductNotes
  alias LagrangeTestKit.RowLevelSecurity, as: Enforce

  @table "product_notes"

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_kernel,
      tenant_content_domains: [Notes, ProductNotes]
    )

    for %{name: name, up: up} <- AshPostgres.DataLayer.Info.custom_statements(ProductNote),
        name in [:lagrange_tenant_policy, :lagrange_tenant_base_policy],
        do: TestRepo.query!(up)

    [a, b] = [Ecto.UUID.generate(), Ecto.UUID.generate()]

    for {tenant, body} <- [{a, "a-only"}, {b, "b-only"}] do
      ProductNote
      |> Ash.Changeset.for_create(:create, %{body: body}, tenant: tenant)
      |> Ash.create!(authorize?: false)
    end

    %{a: a, b: b}
  end

  @tag scenario: "platform/FR-248/S2"
  test "the switch enforces the policy, and the coverage check counts the table", ctx do
    Enforce.enforced(TestRepo, RowLevelSecurity.tables(), fn ->
      assert {:ok, []} =
               TestRepo.with_tenant(ctx.a, fn ->
                 %{rows: rows} =
                   TestRepo.query!(~s{SELECT body FROM "#{@table}" WHERE tenant_id = $1::uuid}, [
                     Ecto.UUID.dump!(ctx.b)
                   ])

                 rows
               end)

      assert {:ok, [["a-only"]]} =
               TestRepo.with_tenant(ctx.a, fn ->
                 %{rows: rows} = TestRepo.query!(~s{SELECT body FROM "#{@table}"})
                 rows
               end)

      assert %{@table => true} = RowLevelSecurity.status(TestRepo)
    end)

    assert @table in RowLevelSecurity.tables()

    coverage = RowLevelSecurity.coverage(TestRepo)
    refute @table in coverage.missing
    refute @table in coverage.unmigrated
    refute "lagrange_tenant on #{@table}" in coverage.orphans
  end
end
