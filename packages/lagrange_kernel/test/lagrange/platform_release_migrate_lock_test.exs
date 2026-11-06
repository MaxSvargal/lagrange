defmodule Lagrange.Platform.Release.MigrateLockTest do
  @moduledoc """
  A migration that cannot get its lock gives up within the bound, lets the
  table's traffic through, and applies once the lock is free
  (`deployment/FR-072/S2`).
  """
  # Sync: shared_sandbox -- it commits a table and a schema_migrations row no sandbox rolls back.
  use ExUnit.Case, async: false

  alias Lagrange.Platform.TestRepo

  @read_budget 8_000

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    n = System.unique_integer([:positive])
    table = "migrate_lock_probe_#{n}"
    version = 29_990_101_000_000 + n

    File.write!(Path.join(dir, "#{version}_probe.exs"), """
    defmodule Lagrange.Platform.Release.MigrateLockTest.Probe#{n} do
      use Ecto.Migration

      def change do
        alter table(:#{table}) do
          add :added, :text
        end
      end
    end
    """)

    admin = connect()
    Postgrex.query!(admin, "CREATE TABLE #{table} (id bigint)", [])

    on_exit(fn ->
      cleanup = connect()
      Postgrex.query!(cleanup, "DROP TABLE IF EXISTS #{table}", [])
      Postgrex.query!(cleanup, "DELETE FROM schema_migrations WHERE version = $1", [version])
      GenServer.stop(cleanup)
    end)

    %{table: table, version: version, dir: dir, admin: admin}
  end

  @tag subject: "deployment/FR-072/S2"
  test "reads and writes go on while the migration waits, and it applies after release",
       %{table: table, version: version, dir: dir, admin: admin} do
    test = self()

    holder =
      spawn_link(fn ->
        conn = connect()

        Postgrex.transaction(
          conn,
          fn tx ->
            Postgrex.query!(tx, "SELECT count(*) FROM #{table}", [])
            send(test, :held)

            receive do
              :release -> :ok
            end
          end,
          timeout: :infinity
        )

        send(test, :released)
      end)

    assert_receive :held, 5_000

    migration =
      Task.async(fn ->
        Lagrange.Platform.Release.run_bounded(TestRepo, fn pid ->
          Ecto.Migrator.run(TestRepo, [dir], :up, all: true, dynamic_repo: pid, log: false)
        end)
      end)

    Postgrex.query!(admin, migration_queued(table), [], timeout: 5_000)

    assert {:ok, _} =
             Postgrex.query(admin, "SELECT count(*) FROM #{table}", [], timeout: @read_budget)

    assert {:ok, _} =
             Postgrex.query(admin, "INSERT INTO #{table} VALUES (1)", [], timeout: @read_budget)

    send(holder, :release)
    assert_receive :released, 5_000

    assert Task.await(migration, 30_000) == [version]

    assert %{rows: [[1]]} =
             Postgrex.query!(
               admin,
               "SELECT count(*) FROM information_schema.columns WHERE table_name = $1 AND column_name = 'added'",
               [table]
             )
  end

  defp migration_queued(table) do
    """
    DO $$ BEGIN
      WHILE NOT EXISTS (
        SELECT 1 FROM pg_locks l JOIN pg_class c ON c.oid = l.relation
        WHERE c.relname = '#{table}' AND NOT l.granted
      ) LOOP
        PERFORM pg_sleep(0.05);
      END LOOP;
    END $$
    """
  end

  defp connect do
    {:ok, conn} =
      TestRepo.config()
      |> Keyword.take([:hostname, :port, :username, :password, :database, :socket_dir])
      |> Postgrex.start_link()

    conn
  end
end
