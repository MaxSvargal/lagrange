defmodule KitTest.Setup do
  @moduledoc """
  The tables and policies the kit's own suite needs after its repo starts; the test helper
  names it through `config :lagrange_test_kit, LagrangeTestKit, after: ...` (`testing/FR-1620`).
  """

  def run do
    tenant = "tenant_id = NULLIF(current_setting('lagrange.tenant', true), '')::uuid"
    named = "tenant_id = NULLIF(current_setting('kit.tenant', true), '')::uuid"

    for sql <- [
          "CREATE TABLE IF NOT EXISTS kit_subscribers (id bigserial PRIMARY KEY, email text NOT NULL)",
          "CREATE TABLE IF NOT EXISTS kit_counted_rows (id bigserial PRIMARY KEY, email text NOT NULL)",
          "INSERT INTO kit_counted_rows (email) SELECT 'committed-elsewhere@example.com' " <>
            "WHERE NOT EXISTS (SELECT 1 FROM kit_counted_rows)",
          "CREATE TABLE IF NOT EXISTS kit_isolated_rows " <>
            "(id uuid PRIMARY KEY, tenant_id uuid NOT NULL, title text NOT NULL)",
          "DROP POLICY IF EXISTS lagrange_tenant ON kit_isolated_rows",
          "CREATE POLICY lagrange_tenant ON kit_isolated_rows USING (#{tenant}) WITH CHECK (#{tenant})",
          "CREATE TABLE IF NOT EXISTS kit_named_rows " <>
            "(id uuid PRIMARY KEY, tenant_id uuid NOT NULL, title text NOT NULL)",
          "DROP POLICY IF EXISTS tenant_isolation ON kit_named_rows",
          "CREATE POLICY tenant_isolation ON kit_named_rows USING (#{named}) WITH CHECK (#{named})"
        ],
        do: Ecto.Adapters.SQL.query!(KitTest.Repo, sql, [])

    Ecto.Migrator.run(KitTest.Repo, [{1, KitTest.ObanJobs}], :up, all: true, log: false)
  end
end
