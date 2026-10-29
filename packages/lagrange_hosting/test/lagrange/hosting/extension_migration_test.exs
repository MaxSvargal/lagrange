defmodule Lagrange.Hosting.ExtensionMigrationTest do
  @moduledoc """
  A generated application's extension migration runs as its store role on a
  database the server could not give every extension (`sandbox/FR-247`).
  """
  use Lagrange.Platform.DataCase, async: true

  @moduletag :machine_global
  @moduletag shares: [:pg_cluster]

  alias Lagrange.Hosting.DataStore
  alias Lagrange.Platform.Release.Database

  defp migration_statements do
    recorded = Jason.decode!(LagrangeGen.Extensions.snapshot())["installed"]

    Enum.flat_map(LagrangeGen.Extensions.installed() -- recorded, fn
      "ash-functions" ->
        []

      name when is_binary(name) ->
        [~s(CREATE EXTENSION IF NOT EXISTS "#{name}")]

      module ->
        {_name, _version, install, _uninstall} = module.extension()
        {:execute, _, [sql]} = Code.string_to_quoted!(install.(0))
        [sql]
    end)
  end

  @tag subject:
         "Lagrange.Hosting.DataStore/database-missing-vector-still-takes-generated-migration"
  test "a database missing vector still takes the generated migration" do
    sandbox_id = Ash.UUID.generate()
    on_exit(fn -> DataStore.destroy(sandbox_id) end)
    assert {:ok, store} = DataStore.create(sandbox_id)

    {:ok, admin} =
      DataStore.config()
      |> Database.superuser_config(default: "postgres")
      |> Keyword.put(:database, store.data_store_ref)
      |> Postgrex.start_link()

    Postgrex.query!(admin, "DROP EXTENSION vector", [])
    GenServer.stop(admin)

    {:ok, conn} = DataStore.connect_as(store.role, store.secret, store.data_store_ref)

    try do
      for statement <- migration_statements() do
        assert {:ok, _} = DataStore.query(conn, statement)
      end

      {:ok, %{rows: rows}} = DataStore.query(conn, "SELECT extname FROM pg_extension")
      assert "pg_trgm" in List.flatten(rows)
    after
      DataStore.close(conn)
    end
  end
end
