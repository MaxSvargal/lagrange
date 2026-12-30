defmodule LagrangeTestKit.TenantTableTest do
  use KitTest.DataCase,
    async: false,
    reason: "commits a table every reader across tenants sees"

  @moduletag :committing

  alias LagrangeTestKit.Database

  defp sql(statement, params \\ []), do: Ecto.Adapters.SQL.query!(KitTest.Repo, statement, params)

  @tag scenario: "testing/FR-2190/S1"
  test "testing/FR-2190: a declared tenant table is deleted with its tenant" do
    id = Ecto.UUID.bingenerate()
    sql("CREATE TABLE kit_companies (id uuid PRIMARY KEY)")

    try do
      sql("INSERT INTO kit_companies (id) VALUES ($1)", [id])

      LagrangeTestKit.Config.with_config(:lagrange_test_kit, [
        {Database, [tenant_table: "kit_companies"]}
      ])

      assert Database.tenant_table() == "kit_companies"
      Database.delete_tenant!(KitTest.Repo, Ecto.UUID.cast!(id))
      assert sql("SELECT 1 FROM kit_companies WHERE id = $1", [id]).num_rows == 0
    after
      sql("DROP TABLE kit_companies")
    end
  end
end
