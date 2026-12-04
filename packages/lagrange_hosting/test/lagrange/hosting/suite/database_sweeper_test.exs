defmodule Lagrange.Hosting.Suite.DatabaseSweeperTest do
  @moduledoc """
  The sweep's proof of ownership and its drop (`testing/FR-922`), on a server of the
  test's own: a sweep's mistake there costs nobody else's sandbox.
  """
  # Sync: node_global -- it points the sandbox database at a server of its own
  use Lagrange.Platform.DataCase, async: false

  import LagrangeTestKit.Config, only: [with_config: 2, without_config: 2]
  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Hosting.DataStore
  alias Lagrange.Hosting.Suite.{DatabaseSweeper, RunMark}
  alias LagrangeTestKit.Database

  @moduletag :machine_global
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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

    {:ok, %{databases: databases, roles: roles}} = DataStore.inventory()
    databases |> Enum.concat(roles) |> Enum.uniq() |> Enum.each(&DataStore.drop_by_identifier/1)
    id = Ash.UUID.generate()
    {:ok, _} = DataStore.create(id)
    {:ok, name: DataStore.identifier(id), id: id}
  end

  defp databases do
    {:ok, %{databases: databases}} = DataStore.inventory()
    databases
  end

  defp mark(dir, pid, names) do
    path = Path.join(dir, to_string(pid))
    File.write!(path, Enum.map_join(names, &(&1 <> "\n")))
    path
  end

  defp exited_pid do
    {output, 0} = System.cmd("sh", ["-c", "echo $$"])
    String.trim(output)
  end

  describe "a mark of an exited run of this worktree" do
    @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/drops-leaked"
    test "drops the database and role it names, and goes", %{name: name, tmp_dir: dir} do
      path = mark(dir, exited_pid(), [name])

      assert DatabaseSweeper.sweep(marks: dir) == 1

      assert {:ok, %{databases: [], roles: []}} = DataStore.inventory()
      refute File.exists?(path)
    end

    @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/reads-this-worktrees-marks"
    test "reads the marks under this worktree's build path", %{name: name} do
      File.mkdir_p!(RunMark.dir(:database))
      path = mark(RunMark.dir(:database), exited_pid(), [name])

      assert DatabaseSweeper.sweep() >= 1

      refute name in databases()
      refute File.exists?(path)
    end

    @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/already-gone"
    test "goes when what it names is already gone", %{tmp_dir: dir} do
      path = mark(dir, exited_pid(), ["sandbox_gone"])

      assert DatabaseSweeper.sweep(marks: dir) == 0
      refute File.exists?(path)
    end

    @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/leaves-other-names"
    test "takes only what it names", %{name: name, tmp_dir: dir} do
      other = DataStore.identifier(Ash.UUID.generate())
      mark(dir, exited_pid(), [other])

      assert DatabaseSweeper.sweep(marks: dir) == 0
      assert name in databases()
    end

    @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/refused-keeps-the-mark"
    @tag capture_log: true
    test "stays when the server cannot be reached", %{name: name, port: port, tmp_dir: dir} do
      path = mark(dir, exited_pid(), [name])

      with_config(:lagrange_hosting,
        sandbox_database: [
          hostname: "localhost",
          port: port,
          username: "postgres",
          password: "wrong",
          maintenance_database: "no_such_database"
        ]
      )

      assert DatabaseSweeper.sweep(marks: dir) == 0
      assert File.exists?(path)
    end
  end

  describe "what no exited run of this worktree marked" do
    @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/live-run"
    test "leaves a concurrent run's sandbox", %{name: name, tmp_dir: dir} do
      path = mark(dir, System.pid(), [name])

      assert DatabaseSweeper.sweep(marks: dir) == 0
      assert name in databases()
      assert File.exists?(path)
    end

    for {subject, env} <- [
          named_host: [LAGRANGE_DB_HOST: "localhost"],
          database_url: [DATABASE_URL: "ecto://postgres@localhost/postgres"],
          fresh_server: [LAGRANGE_TEST_FRESH_SERVER: "1"],
          partition: [MIX_TEST_PARTITION: "2"],
          declared_shared_server: [LAGRANGE_TEST_SHARED_SERVER: "1"]
        ] do
      @env env
      @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/unmarked-#{subject}"
      test "leaves an unmarked sandbox: #{subject}", %{name: name, tmp_dir: dir} do
        with_env(@env)

        assert DatabaseSweeper.sweep(marks: dir) == 0
        assert name in databases()
      end
    end

    @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/another-worktree"
    test "leaves another worktree's leftover, whose mark is under its own build path", %{
      name: name,
      tmp_dir: dir
    } do
      theirs = Path.join(dir, "their_build/sandbox_marks/database")
      File.mkdir_p!(theirs)
      mark(theirs, exited_pid(), [name])

      assert DatabaseSweeper.sweep(marks: Path.join(dir, "ours")) == 0
      assert name in databases()
    end
  end

  describe "marking" do
    @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/marks-before-creating"
    @tag capture_log: true
    test "a sandbox is marked before the server is asked for it", %{port: port} do
      :ok = RunMark.attach()
      id = Ash.UUID.generate()

      with_config(:lagrange_hosting,
        sandbox_database: [
          hostname: "localhost",
          port: port,
          username: "postgres",
          password: "wrong",
          maintenance_database: "no_such_database"
        ]
      )

      assert {:error, _reason} = DataStore.create(id)

      marks = File.read!(Path.join(RunMark.dir(:database), System.pid()))
      assert DataStore.identifier(id) in String.split(marks, "\n")
    end
  end

  describe "when it cannot reach the maintenance role" do
    @tag subject: "Lagrange.Hosting.Suite.DatabaseSweeper.sweep/0/no-config"
    @tag capture_log: true
    test "answers 0 with no sandbox database configured", %{name: name, tmp_dir: dir} do
      mark(dir, exited_pid(), [name])
      without_config(:lagrange_hosting, [:sandbox_database])

      assert DatabaseSweeper.sweep(marks: dir) == 0
    end
  end
end
