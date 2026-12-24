# protects: testing/FR-2190 a product's tenant is deleted with its rows without a tenant column, past triggers, and a killed run's tenants are swept under a lock
defmodule KitTest.Examples.TenantCleanupTest do
  use ExUnit.Case, async: false

  alias LagrangeTestKit.Database

  defmodule Swept do
    def config,
      do: Keyword.put(KitTest.Repo.config(), :database, "lagrange_test_#{System.pid()}_cleanup")
  end

  defmodule Dev do
    def config, do: [database: "shop_dev"]
  end

  @schema [
    "CREATE TABLE kit_companies (id uuid PRIMARY KEY)",
    "CREATE TABLE kit_identities (id uuid PRIMARY KEY)",
    "CREATE TABLE kit_members (tenant_id uuid REFERENCES kit_companies, identity_id uuid REFERENCES kit_identities)",
    "CREATE TABLE kit_log (tenant_id uuid)",
    "CREATE FUNCTION kit_refuse() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE 'append only'; END $$",
    "CREATE TRIGGER kept BEFORE DELETE ON kit_log FOR EACH ROW EXECUTE FUNCTION kit_refuse()"
  ]

  @identities "DELETE FROM kit_identities WHERE id IN (SELECT identity_id FROM kit_members WHERE tenant_id::text = ANY($1))"

  @login [
    username: System.get_env("LAGRANGE_DB_SUPERUSER", "postgres"),
    password: System.get_env("LAGRANGE_DB_SUPERPASS", "postgres")
  ]

  setup_all do
    database = Swept.config()[:database]
    server!(~s(CREATE DATABASE "#{database}"))
    on_exit(fn -> server!(~s|DROP DATABASE "#{database}" WITH (FORCE)|) end)

    conn = start_supervised!({Postgrex, [database: database] ++ options()})
    Enum.each(@schema, &Postgrex.query!(conn, &1, []))
    %{conn: conn}
  end

  setup %{conn: conn} do
    LagrangeTestKit.Config.with_config(:lagrange_test_kit, [
      {Database, [tenant_table: "kit_companies", cleanup: @login ++ [rows: [@identities]]]}
    ])

    Postgrex.query!(conn, "TRUNCATE kit_companies, kit_identities, kit_log CASCADE", [])
    :ok
  end

  defp server!(sql) do
    {:ok, server} = Postgrex.start_link([database: "postgres"] ++ options())
    Postgrex.query!(server, sql, [], timeout: :infinity)
    GenServer.stop(server)
  end

  defp options do
    Swept.config()
    |> Keyword.take([:hostname, :port, :socket_dir, :socket])
    |> Keyword.merge(@login)
    |> Keyword.merge(queue_target: 60_000, queue_interval: 60_000)
  end

  defp tenant!(conn) do
    [id, identity] = [Ecto.UUID.bingenerate(), Ecto.UUID.bingenerate()]
    Postgrex.query!(conn, "INSERT INTO kit_companies VALUES ($1)", [id])
    Postgrex.query!(conn, "INSERT INTO kit_identities VALUES ($1)", [identity])
    Postgrex.query!(conn, "INSERT INTO kit_members VALUES ($1, $2)", [id, identity])
    Postgrex.query!(conn, "INSERT INTO kit_log VALUES ($1)", [id])
    Ecto.UUID.cast!(id)
  end

  defp counts(conn) do
    for table <- ~w(kit_companies kit_identities kit_members kit_log),
        do: Postgrex.query!(conn, "SELECT 1 FROM #{table}", []).num_rows
  end

  @tag scenario: "testing/FR-2190/S3"
  test "a tenant goes with its rows without a tenant column and its append-only log", %{
    conn: conn
  } do
    [gone, _kept] = [tenant!(conn), tenant!(conn)]

    assert Database.delete_tenant!(Swept, gone) == :ok
    assert counts(conn) == [1, 1, 1, 1]
  end

  @tag :capture_log
  @tag scenario: "testing/FR-2190/S4"
  test "a killed run's tenants are swept, but not while a run that swept is alive", %{conn: conn} do
    for _ <- 1..2, do: tenant!(conn)
    test = self()

    run =
      spawn(fn ->
        send(test, {:swept, Database.sweep_tenants!(Swept)})
        Process.sleep(:infinity)
      end)

    assert_receive {:swept, 8}, 30_000
    tenant!(conn)
    assert Task.await(Task.async(fn -> Database.sweep_tenants!(Swept) end), 30_000) == :busy
    assert counts(conn) == [1, 1, 1, 1]

    Process.exit(run, :kill)
    assert swept_again(100) == 4
  end

  # The server frees a dead run's lock once it notices the closed connection.
  defp swept_again(tries) do
    with :busy when tries > 0 <-
           Task.await(Task.async(fn -> Database.sweep_tenants!(Swept) end), 30_000) do
      Process.sleep(50)
      swept_again(tries - 1)
    end
  end

  @tag scenario: "testing/FR-2190/S4"
  test "a database that is no test's is not swept" do
    assert_raise ArgumentError, ~r/shop_dev is no test database/, fn ->
      Database.sweep_tenants!(Dev)
    end
  end
end
