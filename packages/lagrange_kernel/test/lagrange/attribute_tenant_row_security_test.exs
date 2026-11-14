defmodule Lagrange.Platform.AttributeTenantRowSecurityTest do
  @moduledoc """
  `platform/FR-248`: a table on attribute multitenancy with no
  `tenant_content` is one of the tables the switch enforces and the coverage
  check reads (S2), and a product's opt-out key leaves it out of both and
  sets no tenant (S5).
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

  @opted_out ~S"""
  defmodule Lagrange.Platform.TestSupport.OptedOutNote do
    use Ash.Resource,
      domain: Lagrange.Platform.TestSupport.OptedOutNotes,
      fragments: [Lagrange.Resource.PlatformRepo],
      data_layer: AshPostgres.DataLayer,
      extensions: [Lagrange.Resource]

    postgres do
      table("product_notes")
    end

    tenant_isolation do
      isolated?(:by_check)
      reason("attribute multitenancy filters every read to the scope's tenant")
    end

    attributes do
      uuid_v7_primary_key(:id)
      attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
      attribute(:body, :string, allow_nil?: false, public?: true)
    end

    actions do
      defaults([:read, create: [:body]])
    end

    multitenancy do
      strategy(:attribute)
      attribute(:tenant_id)
    end
  end

  defmodule Lagrange.Platform.TestSupport.OptedOutNotes do
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      resource(Lagrange.Platform.TestSupport.OptedOutNote)
    end
  end
  """

  @tag scenario: "platform/FR-248/S5"
  test "under the product opt-out key, the table is no tenant table and a create sets no tenant",
       ctx do
    LagrangeTestKit.Config.with_config(:lagrange_resource, tenant_policy_from_multitenancy: false)
    # Compiled here, under the key; the consolidated-protocol warning is noise.
    {_modules, _diagnostics} = Code.with_diagnostics(fn -> Code.compile_string(@opted_out) end)
    resource = Lagrange.Platform.TestSupport.OptedOutNote
    domain = Lagrange.Platform.TestSupport.OptedOutNotes

    LagrangeTestKit.Config.with_config(:lagrange_kernel, tenant_content_domains: [Notes, domain])

    assert tenant_settings(fn -> create!(ProductNote, ctx.a) end) == 1
    assert tenant_settings(fn -> create!(resource, ctx.a) end) == 0
    refute @table in RowLevelSecurity.tables()
  end

  defp create!(resource, tenant) do
    resource
    |> Ash.Changeset.for_create(:create, %{body: "counted"}, tenant: tenant)
    |> Ash.create!(authorize?: false)
  end

  defp tenant_settings(fun) do
    me = self()
    id = "fr-248-s5-#{System.unique_integer([:positive])}"
    event = TestRepo.config()[:telemetry_prefix] ++ [:query]

    handler = fn _event, _measure, %{query: sql, params: params}, _ ->
      if sql =~ "set_config" and match?(["lagrange.tenant" | _], params), do: send(me, :set)
    end

    :telemetry.attach(id, event, handler, nil)

    try do
      TestRepo.transaction(fn -> fun.() end)
    after
      :telemetry.detach(id)
    end

    count(0)
  end

  defp count(n) do
    receive do
      :set -> count(n + 1)
    after
      0 -> n
    end
  end
end
