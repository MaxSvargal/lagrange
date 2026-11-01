defmodule Lagrange.Hosting.Suite.DatabaseSweeperTest do
  @moduledoc """
  The sweep's guards and its drop (`testing/FR-922`), on a server of the test's
  own: on the shared one a real sweep would take other runs' sandboxes.
  """
  # Sync: node_global -- it points the sandbox database at a server of its own
  use Lagrange.Platform.DataCase, async: false

  import LagrangeTestKit.Config, only: [with_config: 2, without_config: 2]
  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Hosting.DataStore
  alias Lagrange.Hosting.Suite.DatabaseSweeper
  alias LagrangeTestKit.Database

  @moduletag :machine_global

  @own_server [
    DATABASE_URL: nil,
    LAGRANGE_DB_HOST: nil,
    LAGRANGE_TEST_SHARED_SERVER: nil,
    MIX_TEST_PARTITION: nil,
    LAGRANGE_TEST_FRESH_SERVER: "1"
  ]

  setup_all do
    {:run, run} = Database.open(%{}, "sweeper", own: true)
    on_exit(fn -> Database.close(run) end)
    {:ok, port: run.server.port}
  end

  setup %{port: port} do
    with_config(:lagrange_hosting,
      sandbox_database: [
        hostname: "localhost",
        port: port,
        username: "postgres",
        password: "postgres",
        maintenance_database: "postgres"
      ]
    )

    with_env(@own_server)
    {:ok, %{databases: left}} = DataStore.inventory()
    Enum.each(left, &DataStore.drop_by_identifier/1)
    id = Ash.UUID.generate()
    {:ok, _} = DataStore.create(id)
    {:ok, name: DataStore.identifier(id), id: id}
  end

  defp databases do
    {:ok, %{databases: databases}} = DataStore.inventory()
    databases
  end

  @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/drops-leaked"
  test "drops a leaked database and its role, on a server of its own", %{name: name} do
    assert name in databases()

    assert DatabaseSweeper.sweep() == 1

    assert {:ok, %{databases: [], roles: []}} = DataStore.inventory()
  end

  @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/named-server"
  test "sweeps a server the run names", %{name: name} do
    with_env(LAGRANGE_TEST_FRESH_SERVER: nil, LAGRANGE_DB_HOST: "localhost")

    assert DatabaseSweeper.sweep() == 1
    refute name in databases()
  end

  @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/leaves-other-names"
  test "leaves a database that only shares the prefix", %{id: id} do
    :ok = DataStore.destroy(id)

    {:ok, _} =
      DataStore.Connection.with_connection(:maintenance, fn conn ->
        Postgrex.query(conn, ~s(CREATE DATABASE "sandbox_things"), [])
      end)

    assert DatabaseSweeper.sweep() == 0

    {:ok, %{rows: rows}} =
      DataStore.Connection.with_connection(:maintenance, fn conn ->
        Postgrex.query(conn, "SELECT 1 FROM pg_database WHERE datname = 'sandbox_things'", [])
      end)

    assert rows == [[1]]
  end

  describe "where it may not sweep" do
    for {subject, env} <- [
          partition: [MIX_TEST_PARTITION: "2"],
          declared_shared_server: [LAGRANGE_TEST_SHARED_SERVER: "1"],
          the_one_shared_server: [LAGRANGE_TEST_FRESH_SERVER: nil]
        ] do
      @env env
      @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/#{subject}"
      test "leaves everything: #{subject}", %{name: name} do
        with_env(@env)

        assert DatabaseSweeper.sweep() == 0
        assert name in databases()
      end
    end
  end

  describe "when it cannot reach the maintenance role" do
    @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/no-config"
    @tag capture_log: true
    test "answers 0 with no sandbox database configured" do
      without_config(:lagrange_hosting, [:sandbox_database])

      assert DatabaseSweeper.sweep() == 0
    end

    @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/refused"
    @tag capture_log: true
    test "answers 0 when the server refuses", %{port: port} do
      with_config(:lagrange_hosting,
        sandbox_database: [
          hostname: "localhost",
          port: port,
          username: "postgres",
          password: "wrong",
          maintenance_database: "no_such_database"
        ]
      )

      assert DatabaseSweeper.sweep() == 0
    end
  end
end
