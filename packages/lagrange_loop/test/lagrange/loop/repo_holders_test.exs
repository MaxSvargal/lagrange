defmodule Lagrange.Loop.RepoHoldersTest do
  # protects: a loop process holds the few loop-database connections its role
  # needs, whatever Ecto's default pool, and names itself in
  # `application_name`, so a host counting backends can tell which process
  # holds them (coding-loop/FR-387, coding-loop/FR-388).
  use Lagrange.Loop.Case, async: false

  alias Ecto.Adapters.SQL

  # A second loop repo, started as the mix task starts it, on a real pool
  # outside the sandbox; the queue limits let six holds wait their turn.
  defp start_loop_repo(rest, opts) do
    {repo, options} = Mix.Tasks.Lagrange.Loop.repo_child(rest, opts)

    options =
      options ++
        [name: nil, pool: DBConnection.ConnectionPool, queue_target: 5_000, queue_interval: 5_000]

    start_supervised!(Supervisor.child_spec({repo, options}, id: make_ref()))
  end

  # Six queries at once, each holding its connection a moment: as many
  # backends answer as the pool holds, up to six.
  defp backends(pool) do
    1..6
    |> Task.async_stream(
      fn _ ->
        %{rows: [[pid]]} = SQL.query!(pool, "SELECT pg_backend_pid() FROM pg_sleep(0.2)")
        pid
      end,
      max_concurrency: 6,
      timeout: 30_000
    )
    |> Enum.map(fn {:ok, pid} -> pid end)
    |> Enum.uniq()
    |> length()
  end

  defp named(pool, name) do
    %{rows: [[count]]} =
      SQL.query!(
        pool,
        "SELECT count(*) FROM pg_stat_activity " <>
          "WHERE datname = current_database() AND application_name = $1",
        [name]
      )

    count
  end

  defp application_name(pool) do
    %{rows: [[name]]} = SQL.query!(pool, "SELECT current_setting('application_name')")
    name
  end

  describe "coding-loop/FR-387" do
    @describetag scenario: "coding-loop/FR-387/S1"

    test "a loop run unit holds two connections" do
      pool = start_loop_repo(["run", "close-the-gap"], loop: "04748f36", base: "main")

      assert backends(pool) == 2
      assert named(pool, application_name(pool)) == 2
    end
  end

  describe "coding-loop/FR-387 watch" do
    @describetag scenario: "coding-loop/FR-387/S2"

    test "the watch holds four and a one-off command two" do
      watch = start_loop_repo(["watch"], [])
      assert backends(watch) == 4
      assert named(watch, application_name(watch)) == 4

      status = start_loop_repo(["status"], [])
      assert backends(status) == 2
    end
  end

  describe "coding-loop/FR-388" do
    @describetag scenario: "coding-loop/FR-388/S1"

    test "a run names its loop and first change, the watch its repository" do
      repo = Path.basename(File.cwd!())

      run =
        start_loop_repo(["run", "close-the-gap", "and-another"], loop: "04748f36", base: "main")

      assert application_name(run) == "lagrange-loop:run:04748f36:close-the-gap"
      assert application_name(start_loop_repo(["watch"], [])) == "lagrange-loop:watch:" <> repo
      assert application_name(start_loop_repo(["gc"], [])) == "lagrange-loop:gc:" <> repo
    end

    test "a long change name is cut to PostgreSQL's 63 bytes and the run still connects" do
      change = String.duplicate("keep-the-name-short-", 5)
      pool = start_loop_repo(["run", change], loop: "04748f36", base: "main")

      name = application_name(pool)
      assert byte_size(name) == 63
      assert String.starts_with?("lagrange-loop:run:04748f36:" <> change, name)
      assert backends(pool) == 2
    end
  end
end
