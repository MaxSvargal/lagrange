defmodule Lagrange.Platform.MigrationsMovingTest do
  @moduledoc """
  Setup runs the moves a pending contraction names after the migrations before
  it and before the contraction (`deployment/FR-089`, `deployment/FR-090`).
  """
  # Sync: shared_sandbox -- it commits a table and schema_migrations rows no sandbox rolls back.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Platform.Migrations
  alias Lagrange.Platform.TestRepo

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule FirstMove do
    @moduledoc false
    def report, do: Process.get(:moves).(__MODULE__)
  end

  defmodule SecondMove do
    @moduledoc false
    def report, do: Process.get(:moves).(__MODULE__)
  end

  defmodule NoReport do
    @moduledoc false
    def unrelated, do: :ok
  end

  setup %{tmp_dir: dir} do
    n = System.unique_integer([:positive])
    table = "migrate_moving_probe_#{n}"
    base = 29_990_201_000_000 + n
    versions = Enum.map(0..3, &(base + &1))

    admin = connect()
    Postgrex.query!(admin, "CREATE TABLE #{table} (id bigint, held text, kept text)", [])

    on_exit(fn ->
      cleanup = connect()
      Postgrex.query!(cleanup, "DROP TABLE IF EXISTS #{table}", [])

      Postgrex.query!(cleanup, "DELETE FROM schema_migrations WHERE version = ANY($1)", [versions])

      GenServer.stop(cleanup)
    end)

    %{dir: dir, n: n, table: table, admin: admin, versions: versions}
  end

  defp three(ctx, moves) do
    [expand, contract, later | _] = ctx.versions
    migration(ctx, expand, "Expand", "", "add :moved, :text")
    migration(ctx, contract, "Contract", contraction(moves), "remove :held")
    migration(ctx, later, "Later", "", "add :later, :text")
    [expand, contract, later]
  end

  defp contraction([]), do: "@contraction true"

  defp contraction(moves),
    do: "@contraction true\n  @moves [#{Enum.map_join(moves, ", ", &inspect/1)}]"

  defp recording(ctx) do
    test = self()

    Process.put(:moves, fn move ->
      send(test, {:moved, move, columns(ctx.admin, ctx.table)})
      {:ok, "0 rows"}
    end)
  end

  @tag criterion: "deployment/FR-089/S1"
  @tag scenario: "deployment/FR-089/S1"
  test "the move sees the expansion applied and the contraction pending", ctx do
    [expand, contract, later] = three(ctx, [FirstMove])
    recording(ctx)

    output =
      capture_io(fn ->
        assert {:ok, [^expand, ^contract, ^later]} = migrate(ctx.dir)
      end)

    assert_received {:moved, FirstMove, ["held", "id", "kept", "moved"]}
    assert columns(ctx.admin, ctx.table) == ["id", "kept", "later", "moved"]
    assert output =~ "setup: move #{inspect(FirstMove)} 0 rows"
  end

  @tag criterion: "deployment/FR-089/S2"
  @tag scenario: "deployment/FR-089/S2"
  test "a failed move applies nothing from the contraction on", ctx do
    [expand | _] = three(ctx, [FirstMove])
    Process.put(:moves, fn _move -> {:error, "held (3)"} end)

    assert migrate(ctx.dir) == {:error, "held (3)"}
    assert columns(ctx.admin, ctx.table) == ["held", "id", "kept", "moved"]
    assert applied(ctx.admin, ctx.versions) == [expand]
  end

  @tag criterion: "deployment/FR-090/S1"
  @tag scenario: "deployment/FR-090/S1"
  test "a contraction naming no move applies with no move run", ctx do
    three(ctx, [])
    Process.put(:moves, fn move -> flunk("#{inspect(move)} was named by nothing") end)

    assert {:ok, [_, _, _]} = migrate(ctx.dir)
    assert columns(ctx.admin, ctx.table) == ["id", "kept", "later", "moved"]
  end

  @tag criterion: "deployment/FR-090/S2"
  @tag scenario: "deployment/FR-090/S2"
  test "each contraction's move runs at its own place", ctx do
    [first, between, second, _] = ctx.versions
    migration(ctx, first, "ContractOne", contraction([FirstMove]), "remove :held")
    migration(ctx, between, "Between", "", "add :between, :text")
    migration(ctx, second, "ContractTwo", contraction([SecondMove]), "remove :kept")
    recording(ctx)

    capture_io(fn -> assert {:ok, [^first, ^between, ^second]} = migrate(ctx.dir) end)

    assert_received {:moved, FirstMove, ["held", "id", "kept"]}
    assert_received {:moved, SecondMove, ["between", "id", "kept"]}
    assert columns(ctx.admin, ctx.table) == ["between", "id"]
  end

  @tag criterion: "deployment/FR-090/S4"
  @tag scenario: "deployment/FR-090/S4"
  test "a named move missing from the release stops setup before the contraction", ctx do
    [expand, contract, _later] = three(ctx, [Lagrange.Platform.NoSuchMove])

    assert {:error, message} = migrate(ctx.dir)
    assert message =~ "contraction #{contract}"
    assert message =~ "Lagrange.Platform.NoSuchMove"
    assert applied(ctx.admin, ctx.versions) == [expand]
    assert "held" in columns(ctx.admin, ctx.table)
  end

  @tag criterion: "deployment/FR-090/S4"
  @tag subject: "deployment/FR-090/a-named-move-with-no-report-stops-setup"
  test "a named move with no report/0 stops setup, and the moves before it do not run", ctx do
    [expand, _contract, _later] = three(ctx, [FirstMove, NoReport])
    recording(ctx)

    assert {:error, message} = migrate(ctx.dir)
    assert message =~ inspect(NoReport)
    refute_received {:moved, FirstMove, _}
    assert applied(ctx.admin, ctx.versions) == [expand]
  end

  @tag subject: "deployment/FR-090/an-unrelated-moves-attribute-is-not-a-move"
  test "a contraction whose @moves holds no module names applies with no move run", ctx do
    [first, second, third, _] = ctx.versions

    unrelated = """
    @contraction true
      @moves [{"Old.Name.", "New.Name."},
              {"Older.Name.", "Newer.Name."}]
      def renames, do: @moves
    """

    migration(ctx, first, "Expand", "", "add :moved, :text")
    migration(ctx, second, "ContractTuples", unrelated, "remove :held")
    migration(ctx, third, "ContractAtoms", "@contraction true\n  @moves [:pause]", "remove :kept")
    Process.put(:moves, fn move -> flunk("#{inspect(move)} was named by nothing") end)

    assert {:ok, [^first, ^second, ^third]} = migrate(ctx.dir)
    assert columns(ctx.admin, ctx.table) == ["id", "moved"]
  end

  @tag subject: "deployment/FR-090/a-moves-line-in-a-moduledoc-is-not-a-move"
  test "a @moves line in a contraction's moduledoc is not a move", ctx do
    [_expand, contract, _later] = three(ctx, [])

    doc = """
    @moduledoc \"\"\"
      A guarded contraction names its moves:

      @moves [Lagrange.Platform.NoSuchMove]
      \"\"\"
      @contraction true
    """

    migration(ctx, contract, "Contract", doc, "remove :held")
    Process.put(:moves, fn move -> flunk("#{inspect(move)} was named by nothing") end)

    assert {:ok, [_, ^contract, _]} = migrate(ctx.dir)
  end

  defp migrate(dir) do
    Lagrange.Platform.Release.run_bounded(TestRepo, fn pid ->
      Migrations.migrate_moving(TestRepo, [dir], dynamic_repo: pid, log: false)
    end)
  end

  defp migration(ctx, version, name, mark, body) do
    File.write!(Path.join(ctx.dir, "#{version}_#{String.downcase(name)}.exs"), """
    defmodule Lagrange.Platform.MigrationsMovingTest.#{name}#{ctx.n} do
      use Ecto.Migration

      #{mark}

      def change do
        alter table(:migrate_moving_probe_#{ctx.n}) do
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
