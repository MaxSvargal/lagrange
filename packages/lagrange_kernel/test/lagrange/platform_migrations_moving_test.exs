defmodule Lagrange.Platform.MigrationsMovingTest do
  @moduledoc """
  A data move runs after the migrations before a pending contraction and
  before the contraction itself, and a failed move leaves the contraction
  unapplied (`agents/FR-546/S2`).
  """
  # Sync: shared_sandbox -- it commits a table and schema_migrations rows no sandbox rolls back.
  use ExUnit.Case, async: false

  alias Lagrange.Platform.Migrations
  alias Lagrange.Platform.TestRepo

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    n = System.unique_integer([:positive])
    table = "migrate_moving_probe_#{n}"
    expand = 29_990_201_000_000 + n
    contract = expand + 1
    later = expand + 2

    migration(dir, expand, n, "Expand", "", "add :moved, :text")
    migration(dir, contract, n, "Contract", "@contraction true", "remove :held")
    migration(dir, later, n, "Later", "", "add :later, :text")

    admin = connect()
    Postgrex.query!(admin, "CREATE TABLE #{table} (id bigint, held text)", [])

    on_exit(fn ->
      cleanup = connect()
      Postgrex.query!(cleanup, "DROP TABLE IF EXISTS #{table}", [])

      Postgrex.query!(cleanup, "DELETE FROM schema_migrations WHERE version = ANY($1)", [
        [expand, contract, later]
      ])

      GenServer.stop(cleanup)
    end)

    %{dir: dir, table: table, admin: admin, versions: [expand, contract, later]}
  end

  @tag subject: "Lagrange.Platform.Migrations/move-sees-expand-applied-contract-pending"
  test "the move sees the expansion applied and the contraction pending", ctx do
    [expand, contract, later] = ctx.versions
    test = self()

    moves = fn ->
      send(test, {:columns, columns(ctx.admin, ctx.table)})
      :ok
    end

    assert {:ok, [^expand, ^contract, ^later]} = migrate(ctx.dir, moves)
    assert_received {:columns, ["held", "id", "moved"]}
    assert columns(ctx.admin, ctx.table) == ["id", "later", "moved"]
  end

  @tag subject: "Lagrange.Platform.Migrations/failed-move-applies-nothing-from-contraction"
  test "a failed move applies nothing from the contraction on", ctx do
    [expand | _] = ctx.versions

    assert migrate(ctx.dir, fn -> {:error, "held (3)"} end) == {:error, "held (3)"}
    assert columns(ctx.admin, ctx.table) == ["held", "id", "moved"]
    assert applied(ctx.admin, ctx.versions) == [expand]
  end

  defp migrate(dir, moves) do
    Lagrange.Platform.Release.run_bounded(TestRepo, fn pid ->
      Migrations.migrate_moving(TestRepo, [dir], moves, dynamic_repo: pid, log: false)
    end)
  end

  defp migration(dir, version, n, name, mark, body) do
    File.write!(Path.join(dir, "#{version}_#{String.downcase(name)}.exs"), """
    defmodule Lagrange.Platform.MigrationsMovingTest.#{name}#{n} do
      use Ecto.Migration

      #{mark}

      def change do
        alter table(:migrate_moving_probe_#{n}) do
          #{body}
        end
      end
    end
    """)
  end

  defp columns(conn, table) do
    %{rows: rows} =
      Postgrex.query!(
        conn,
        "SELECT column_name FROM information_schema.columns WHERE table_name = $1 ORDER BY 1",
        [table]
      )

    List.flatten(rows)
  end

  defp applied(conn, versions) do
    %{rows: rows} =
      Postgrex.query!(
        conn,
        "SELECT version FROM schema_migrations WHERE version = ANY($1) ORDER BY 1",
        [versions]
      )

    List.flatten(rows)
  end

  defp connect do
    {:ok, conn} =
      TestRepo.config()
      |> Keyword.take([:hostname, :port, :username, :password, :database, :socket_dir])
      |> Postgrex.start_link()

    conn
  end
end
