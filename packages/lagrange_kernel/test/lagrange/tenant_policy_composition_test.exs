defmodule Lagrange.Platform.TenantPolicyCompositionTest do
  @moduledoc """
  `platform/FR-248`: the derived tenant policy only narrows a product's own
  policy on the same table, and alone admits exactly the current tenant's
  rows (S7, S8).
  """
  # Sync: app_env, shared_sandbox -- enforcing alters the table, locking it for every test until the sandbox rolls back.
  use Lagrange.Platform.DataCase, async: false

  alias Lagrange.Platform.TestRepo
  alias Lagrange.Platform.TestSupport.ProductNote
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
