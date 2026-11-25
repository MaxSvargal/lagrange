{:ok, _started} =
  Supervisor.start_link(
    [
      KitTest.Endpoint,
      {LagrangeTestKit.Shares, resources: [kit_port: 1, kit_machine: {:machine, 1}]}
    ],
    strategy: :one_for_one
  )

LagrangeTestKit.start(
  repos: [KitTest.Repo],
  migrations: [],
  after: fn ->
    tenant = "tenant_id = NULLIF(current_setting('lagrange.tenant', true), '')::uuid"
    named = "tenant_id = NULLIF(current_setting('kit.tenant', true), '')::uuid"

    for sql <- [
          "CREATE TABLE IF NOT EXISTS kit_subscribers (id bigserial PRIMARY KEY, email text NOT NULL)",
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
  end,
  sandbox: :manual
)
