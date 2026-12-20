defmodule KitTest.Examples.TenantTableTest do
  use KitTest.DataCase, async: false

  @moduletag :committing

  alias LagrangeTestKit.Database

  defp outside(fun) do
    fn ->
      :ok = Ecto.Adapters.SQL.Sandbox.checkout(KitTest.Repo, sandbox: false)
      fun.()
    end
    |> Task.async()
    |> Task.await(:infinity)
  end

  defp sql(statement, params \\ []), do: Ecto.Adapters.SQL.query!(KitTest.Repo, statement, params)

  defp count(table, id),
    do: outside(fn -> sql(~s|SELECT 1 FROM "#{table}" WHERE id = $1|, [id]).num_rows end)

  @tag scenario: "testing/FR-2190/S1"
  test "testing/FR-2190: a declared tenant table is deleted with its tenant" do
    id = Ecto.UUID.bingenerate()
    outside(fn -> sql("CREATE TABLE kit_companies (id uuid PRIMARY KEY)") end)
    on_exit(fn -> outside(fn -> sql("DROP TABLE kit_companies") end) end)
    outside(fn -> sql("INSERT INTO kit_companies (id) VALUES ($1)", [id]) end)

    LagrangeTestKit.Config.with_config(:lagrange_test_kit, [
      {Database, [tenant_table: "kit_companies"]}
    ])

    assert Database.tenant_table() == "kit_companies"
    Database.delete_tenant!(KitTest.Repo, Ecto.UUID.cast!(id))
    assert count("kit_companies", id) == 0
  end

  @tag scenario: "testing/FR-2190/S2"
  test "testing/FR-2190: without a declaration the tenant table is tenants" do
    assert Database.tenant_table() == "tenants"
  end
end
