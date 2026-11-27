defmodule Lagrange.Loop.LoopDbWaitTest do
  # protects: coding-loop/FR-734 a loop command refused for the loop database's
  # limit waits with backoff, says so within 10 seconds and each minute, runs
  # once a connection frees, ends with exit 75 past 10 minutes and ends at once
  # on any other error; coding-loop/FR-735 setup waits for a held migration
  # lock the same way and then migrates.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the commands change the process cwd, and one takes the schema_migrations lock"

  alias Lagrange.Loop.{DbWait, Repo}

  @named "no loop database connection after 10 minutes; the loop database is at its limit"

  defp refused(code, message),
    do: %Postgrex.Error{
      postgres: %{code: code, message: message, severity: "FATAL", pg_code: "x"}
    }

  defp full, do: refused(:too_many_connections, "too many connections for database \"l\"")

  # A clock the sleeps advance, kept in the test's own process.
  defp wait(extra) do
    Process.put(:clock, 0)

    [
      now: fn -> Process.get(:clock) end,
      sleep: fn ms -> Process.put(:clock, Process.get(:clock) + ms) end
    ] ++ extra
  end

  # `connect` refuses with the errors in turn, then connects.
  defp refusing(errors) do
    Process.put(:errors, errors)

    fn ->
      case Process.get(:errors) do
        [] -> {:ok, :connected}
        [e | rest] -> Process.put(:errors, rest) && {:error, e}
      end
    end
  end

  defp loop!(root, args, db_wait) do
    LagrangeTestKit.Shell.capture()

    File.cd!(root, fn ->
      Mix.Tasks.Lagrange.Loop.command(args, db_wait: db_wait)
    end)
  end

  defp said(acc \\ []) do
    receive do
      {:mix_shell, _kind, [text]} -> said([text | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp waits(lines), do: Enum.filter(lines, &(&1 =~ "waiting for a loop database connection"))

  @tag scenario: "coding-loop/FR-734/S1"
  test "a command waits and runs", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    loop!(root, ["status"], wait(connect: refusing([full(), full(), full()])))

    lines = said()
    assert waits(lines) == ["waiting for a loop database connection: 0s"]
    assert Enum.any?(lines, &(&1 =~ "Runs:"))
    assert Process.get(:clock) <= 10_000
  end

  @tag scenario: "coding-loop/FR-734/S1"
  test "a checkout timeout waits too" do
    timeout = %DBConnection.ConnectionError{message: "dropped from queue", reason: :queue_timeout}

    assert {:ok, :connected} =
             DbWait.run(refusing([timeout]), wait(say: &send(self(), {:say, &1})))

    assert_received {:say, "waiting for a loop database connection: 0s"}
  end

  @tag scenario: "coding-loop/FR-734/S2"
  test "a wait past the bound ends with the named error", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    assert {:shutdown, 75} =
             catch_exit(loop!(root, ["status"], wait(connect: fn -> {:error, full()} end)))

    lines = said()

    assert waits(lines) ==
             for(m <- 0..9, do: "waiting for a loop database connection: #{m * 60}s")

    assert List.last(lines) == @named
    refute Enum.join(lines, "\n") =~ "DBConnection"
    refute Enum.any?(lines, &(&1 =~ "Runs:"))
    assert Process.get(:clock) == 600_000
  end

  @tag scenario: "coding-loop/FR-734/S3"
  test "a wrong password does not wait", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    auth = refused(:invalid_password, "password authentication failed for user \"dev1\"")

    error =
      assert_raise Mix.Error, fn ->
        loop!(root, ["status"], wait(connect: fn -> {:error, auth} end))
      end

    assert error.message =~ "password authentication failed"
    assert waits(said()) == []
    assert Process.get(:clock) == 0
  end

  @tag scenario: "coding-loop/FR-734/S3"
  test "the probe of a real server names its refusal" do
    config = Repo.config()
    assert {:ok, :connected} = DbWait.connect(config)

    assert {:error, error} =
             DbWait.connect(Keyword.put(config, :database, "no_such_loop_database"))

    assert Exception.message(error) =~ "does not exist"
    refute DbWait.full?(error)
  end

  # Another setup: a connection of its own that holds the migration lock.
  defp holder! do
    {:ok, conn} = Postgrex.start_link(Repo.config() |> Keyword.drop([:name, :pool, :pool_size]))
    Postgrex.query!(conn, "BEGIN", [])
    Postgrex.query!(conn, "LOCK TABLE schema_migrations IN SHARE UPDATE EXCLUSIVE MODE", [])
    conn
  end

  @tag scenario: "coding-loop/FR-735/S1"
  test "a migration lock held by another setup", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    conn = holder!()
    clock = wait([])

    sleep = fn ms ->
      clock[:sleep].(ms)
      if Process.get(:clock) >= 20_000, do: Postgrex.query!(conn, "COMMIT", [])
    end

    loop!(root, ["setup"], Keyword.put(clock, :sleep, sleep))

    lines = said()
    assert waits(lines) == ["waiting for a loop database connection: 0s"]
    assert "the loop's database is ready" in lines
    assert Process.get(:clock) >= 20_000
    GenServer.stop(conn)
  end
end
