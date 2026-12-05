defmodule LagrangeTestKit.NamedRunningRepoTest do
  @moduledoc """
  `testing/FR-063`: on a server `DATABASE_URL` names, a repo the application
  already started keeps its database, and `start/1` migrates that database.
  `start/1` runs in a fresh node, where it cannot disturb the running suite.
  """
  use ExUnit.Case, async: true
  # guards: a running repo is migrated where it runs, not on the database DATABASE_URL names

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @code ~S"""
  {:ok, _} = Application.ensure_all_started([:mix, :ecto_sql, :postgrex])

  defmodule Probe.Repo do
    use Ecto.Repo, otp_app: :kit_probe, adapter: Ecto.Adapters.Postgres
  end

  config = :erlang.binary_to_term(Base.decode64!(System.fetch_env!("PROBE_CONFIG")))
  Application.put_env(:kit_probe, Probe.Repo, config ++ [queue_target: 200, queue_interval: 1_000])
  {:ok, _} = Probe.Repo.start_link()

  LagrangeTestKit.start(
    repos: [Probe.Repo],
    migrations: [System.fetch_env!("PROBE_MIGRATIONS")],
    exunit: [autorun: false]
  )

  %{rows: [[found]]} =
    Ecto.Adapters.SQL.query!(Probe.Repo, "SELECT to_regclass($1)::text", [System.fetch_env!("PROBE_TABLE")])

  IO.puts("table #{found}")
  """

  setup %{tmp_dir: dir} do
    suffix = Base.encode16(:crypto.strong_rand_bytes(4), case: :lower)
    table = "fr063_running_#{suffix}"
    version = 20_990_000_000_000 + :rand.uniform(999_999)
    migrations = Path.join(dir, "migrations")
    File.mkdir_p!(migrations)

    File.write!(Path.join(migrations, "#{version}_create.exs"), """
    defmodule LagrangeTestKit.NamedRunningRepoTest.Create#{suffix} do
      use Ecto.Migration
      def change, do: create(table(:#{table}))
    end
    """)

    config =
      Keyword.take(KitTest.Repo.config(), [
        :hostname,
        :port,
        :socket_dir,
        :database,
        :username,
        :password
      ])

    on_exit(fn ->
      {:ok, conn} = Postgrex.start_link(config)
      Postgrex.query!(conn, "DROP TABLE IF EXISTS #{table}", [])
      Postgrex.query!(conn, "DELETE FROM schema_migrations WHERE version = $1", [version])
      GenServer.stop(conn)
    end)

    %{config: config, table: table, migrations: migrations, dir: dir}
  end

  @tag subject: "LagrangeTestKit.start/1/named-running-repo"
  test "a running repo is migrated on its own database, not the one DATABASE_URL names", ctx do
    absent = ctx.config[:database] <> "_absent"

    url =
      "ecto://#{ctx.config[:username]}:#{ctx.config[:password]}@" <>
        "#{ctx.config[:hostname] || "localhost"}:#{ctx.config[:port] || 5432}/#{absent}"

    work = Path.join(ctx.dir, "work")
    File.mkdir_p!(Path.join(work, "test"))

    {output, status} =
      System.cmd("elixir", ["-e", @code],
        cd: work,
        env:
          Gatehouse.Tests.ChildEnv.env([
            {"ERL_LIBS", Path.join(Mix.Project.build_path(), "lib")},
            {"MIX_ENV", "test"},
            {"DATABASE_URL", url},
            {"PROBE_CONFIG", Base.encode64(:erlang.term_to_binary(ctx.config))},
            {"PROBE_MIGRATIONS", ctx.migrations},
            {"PROBE_TABLE", ctx.table}
          ]),
        stderr_to_stdout: true
      )

    assert status == 0, output
    assert output =~ "table #{ctx.table}\n", output
  end
end
