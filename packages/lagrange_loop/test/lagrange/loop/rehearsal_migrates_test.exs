# guards: a lane that adds a loop migration could never rehearse before it landed: the
# rehearsal ran on the host's loop database as migrated by the last `setup`, so its preflight
# and its turn failed with "column ... does not exist" (lane/hold-own-cause, `holds.expires_at`).
# The rehearsal sandbox applies the checkout's pending loop migrations inside its own rolled-back
# transaction (coding-loop/FR-378, coding-loop/FR-474), and the real database never keeps them.
defmodule Lagrange.Loop.RehearsalMigratesTest do
  # The tests alter `loops` and `items` inside the test's sandbox transaction: run alone.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Rehearsal, Repo}

  defp checkout!(dir) do
    root = Path.join(dir, "checkout")
    write!(root, "packages/lagrange_loop/lib/a.ex", "defmodule A, do: nil\n")
    write!(root, "openspec/changes/c/tasks.md", "- [ ] 1.1 Do\n")
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["add", "-A"])
    git!(root, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base"])
    root
  end

  defp cli!(dir) do
    path = Path.join(dir, "fake-claude")
    File.write!(path, "#!/bin/sh\necho '2.1.0 (Claude Code)'\n")
    File.chmod!(path, 0o755)
    path
  end

  # A migrations directory holding one pending migration, `version`, whose body is `body`.
  defp migrations!(dir, version, name, body) do
    path = Path.join(dir, "migrations")
    module = "Lagrange.Loop.RehearsalMigratesTest.#{Macro.camelize(name)}"
    write!(path, "#{version}_#{name}.exs", "defmodule #{module} do\n" <> body <> "end\n")
    path
  end

  defp rehearse(dir, migrations, step, opts \\ []) do
    script = ScriptedAgent.start([Map.put(step, :write, %{"lib/a.ex" => "defmodule A do end\n"})])

    result =
      Rehearsal.run(
        checkout!(dir),
        "c",
        [
          model: "haiku",
          scratch: Path.join(dir, "scratch"),
          migrations: migrations,
          agent: ScriptedAgent,
          agent_opts: [script: script, executable: cli!(dir)]
        ] ++ opts
      )

    {result, ScriptedAgent.requests(script)}
  end

  defp column?(table, column) do
    %{rows: [[n]]} =
      Repo.query!(
        "SELECT count(*) FROM information_schema.columns WHERE table_name = $1 AND column_name = $2",
        [table, column]
      )

    n > 0
  end

  defp migrated?(version) do
    %{rows: [[n]]} =
      Repo.query!("SELECT count(*) FROM schema_migrations WHERE version = $1", [version])

    n > 0
  end

  test "a pending migration adds the column the rehearsal's turn reads, and the database never keeps it",
       %{dir: dir} do
    migrations =
      migrations!(dir, 29_990_101_000_000, "add_rehearsal_probe", """
        use Ecto.Migration

        def change do
          alter table(:loops) do
            add(:rehearsal_probe, :text)
          end
        end
      """)

    probe = fn _request -> Repo.query!("SELECT rehearsal_probe FROM loops LIMIT 0") end

    {result, requests} = rehearse(dir, migrations, %{run: probe})

    assert {:ok, :converged, _path} = result
    assert [_] = requests
    refute column?("loops", "rehearsal_probe")
    refute migrated?(29_990_101_000_000)
  end

  test "a database missing a column a pending migration adds passes the preflight, and keeps lacking it",
       %{dir: dir} do
    Repo.query!("ALTER TABLE items DROP COLUMN target")

    migrations =
      migrations!(dir, 29_990_101_000_001, "add_items_target_back", """
        use Ecto.Migration

        def change do
          alter table(:items) do
            add(:target, :text)
          end
        end
      """)

    {result, requests} = rehearse(dir, migrations, %{})

    assert {:ok, :converged, _path} = result
    assert [_] = requests
    refute column?("items", "target")
  end

  test "a pending migration that disables its DDL transaction stops the rehearsal, naming it",
       %{dir: dir} do
    migrations =
      migrations!(dir, 29_990_101_000_002, "index_loops_concurrently", """
        use Ecto.Migration

        @disable_ddl_transaction true

        def change do
          create(index(:loops, [:repo_root], name: "loops_probe_index", concurrently: true))
        end
      """)

    {result, requests} = rehearse(dir, migrations, %{})

    assert {:error, text} = result
    assert text =~ "29990101000002_index_loops_concurrently.exs"
    assert text =~ "disables its DDL transaction"
    assert text =~ "mix lagrange.loop setup"
    assert requests == []
  end

  # Another connection, as the live loop reading `table`, holds its lock in an open transaction
  # until it stops; it is linked to the test, so it stops with it at the latest.
  defp hold_lock!(table) do
    {:ok, conn} = Postgrex.start_link(Keyword.drop(Repo.config(), [:pool, :pool_size]))
    Postgrex.query!(conn, "BEGIN", [])
    Postgrex.query!(conn, "LOCK TABLE #{table} IN ACCESS SHARE MODE", [])
    conn
  end

  test "a pending migration waiting on a table the live loop holds stops the rehearsal fast, naming the table",
       %{dir: dir} do
    holder = hold_lock!("loops")

    migrations =
      migrations!(dir, 29_990_101_000_003, "add_loops_probe_locked", """
        use Ecto.Migration

        def change do
          alter table(:loops) do
            add(:rehearsal_locked_probe, :text)
          end
        end
      """)

    {result, requests} = rehearse(dir, migrations, %{}, lock_timeout_ms: 200)
    GenServer.stop(holder)

    assert {:error, text} = result
    assert text =~ "29990101000003_add_loops_probe_locked.exs"
    assert text =~ ~s("loops")
    assert text =~ "lock"
    assert requests == []
    # The wait is bounded by the lock timeout, the turn's or the preflight's, not by the wall
    # clock of a loaded machine; with none the rehearsal waits on the holder for good.
    assert text =~ ~r/waited more than (200|500) ms for a lock/
    refute column?("loops", "rehearsal_locked_probe")
  end
end
