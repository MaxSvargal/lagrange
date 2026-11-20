defmodule LagrangeApp.ReleaseFixture do
  @moduledoc """
  A product for the release kit's tests (`deployment/FR-390` to `FR-392`): an
  OTP application with a Repo, Oban run through `AshOban.config/2` over a
  domain with a cron schedule, and an endpoint that binds its port when
  `server: true`. Also the scratch databases and roles the tests read.
  """

  @app :lagrange_app_release_fixture

  defmodule Repo do
    @moduledoc false
    use Ecto.Repo, otp_app: :lagrange_app_release_fixture, adapter: Ecto.Adapters.Postgres
  end

  defmodule Report do
    @moduledoc false
    use Ash.Resource,
      domain: LagrangeApp.ReleaseFixture.Domain,
      extensions: [AshOban]

    actions do
      action :tick do
        run(fn _input, _context -> :ok end)
      end
    end

    oban do
      scheduled_actions do
        schedule(:tick, "* * * * *",
          action: :tick,
          queue: :reports,
          worker_module_name: LagrangeApp.ReleaseFixture.Report.AshOban.ActionWorker.Tick
        )
      end
    end
  end

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      resource(LagrangeApp.ReleaseFixture.Report)
    end
  end

  defmodule Endpoint do
    @moduledoc false
    use GenServer

    def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

    @impl GenServer
    def init(nil) do
      config = Application.get_env(:lagrange_app_release_fixture, __MODULE__, [])

      if config[:server] do
        case :gen_tcp.listen(config[:port], ip: {127, 0, 0, 1}) do
          {:ok, socket} -> {:ok, socket}
          {:error, reason} -> {:stop, reason}
        end
      else
        {:ok, nil}
      end
    end
  end

  defmodule Application do
    @moduledoc false
    use Elixir.Application

    @impl Elixir.Application
    def start(_type, _args) do
      oban = Elixir.Application.fetch_env!(:lagrange_app_release_fixture, Oban)

      Supervisor.start_link(
        [
          LagrangeApp.ReleaseFixture.Repo,
          {Oban, AshOban.config([LagrangeApp.ReleaseFixture.Domain], oban)},
          LagrangeApp.ReleaseFixture.Endpoint
        ],
        strategy: :one_for_one
      )
    end
  end

  defmodule Migration do
    @moduledoc false
    use Ecto.Migration

    def up, do: Oban.Migration.up()
    def down, do: Oban.Migration.down()
  end

  @doc "The fixture's OTP application name."
  def app, do: @app

  @doc """
  The production settings of the fixture: the Repo at `url`, Oban with its
  queues and a cron plugin, and the endpoint on `port`, serving when `server`.
  """
  def production(url, port, server) do
    [
      {Repo, [url: url, pool_size: 2]},
      {Oban,
       [
         repo: Repo,
         queues: [default: 2, reports: 1],
         plugins: [{Oban.Plugins.Cron, crontab: []}]
       ]},
      {Endpoint, [server: server, port: port]}
    ]
  end

  @doc "Loads the fixture application with `env` as its environment."
  def load!(env) do
    spec = [
      description: ~c"release kit fixture",
      vsn: ~c"0.1.0",
      modules: [],
      registered: [],
      applications: [:kernel, :stdlib, :elixir, :logger, :ecto_sql, :postgrex, :oban],
      mod: {Application, []},
      env: env
    ]

    :ok = :application.load({:application, @app, spec})
  end

  @doc "Stops and unloads the fixture application."
  def unload do
    _ = Elixir.Application.stop(@app)
    _ = Elixir.Application.unload(@app)
    :ok
  end

  @doc "Creates the Oban tables in the database the loaded fixture's Repo names."
  def migrate! do
    {:ok, _, _} =
      Ecto.Migrator.with_repo(Repo, &Ecto.Migrator.run(&1, [{1, Migration}], :up, all: true))

    :ok
  end

  @doc "The URL of a database on the test server, closed when the caller's test or module exits."
  def server! do
    case LagrangeTestKit.Database.open(System.get_env(), "lagrange_app_release") do
      {:named, url} ->
        url

      {:run, run} ->
        ExUnit.Callbacks.on_exit(fn -> LagrangeTestKit.Database.close(run) end)
        run.url
    end
  end

  @doc "A fresh empty database on the server `url` names, dropped when the test exits."
  def database!(url) do
    name = "lagrange_app_release_#{System.unique_integer([:positive])}"
    admin!(url, ~s(CREATE DATABASE "#{name}"))

    ExUnit.Callbacks.on_exit(fn ->
      admin!(url, ~s[DROP DATABASE IF EXISTS "#{name}" WITH (FORCE)])
    end)

    url |> URI.parse() |> Map.put(:path, "/" <> name) |> URI.to_string()
  end

  @doc """
  A login role on `url`'s server that may connect to `url`'s database,
  select from each of `tables` and create nothing; returns `url` as that
  role. Dropped when the test exits.
  """
  def reader!(url, tables \\ []) do
    role = "lagrange_app_reader_#{System.unique_integer([:positive])}"
    database = url |> URI.parse() |> Map.fetch!(:path) |> String.trim_leading("/")
    admin!(url, ~s(CREATE ROLE "#{role}" LOGIN PASSWORD 'reader'))

    ExUnit.Callbacks.on_exit(fn ->
      query!(url, ~s(DROP OWNED BY "#{role}"))
      admin!(url, ~s(DROP ROLE IF EXISTS "#{role}"))
    end)

    query!(url, ~s(REVOKE CREATE, TEMPORARY ON DATABASE "#{database}" FROM PUBLIC))
    query!(url, "REVOKE CREATE ON SCHEMA public FROM PUBLIC")
    query!(url, ~s(GRANT CONNECT ON DATABASE "#{database}" TO "#{role}"))
    query!(url, ~s(GRANT USAGE ON SCHEMA public TO "#{role}"))
    for table <- tables, do: query!(url, ~s(GRANT SELECT ON "#{table}" TO "#{role}"))

    url |> URI.parse() |> Map.put(:userinfo, "#{role}:reader") |> URI.to_string()
  end

  @doc "The relations `url`'s role owns in its database."
  def owned(url) do
    %{rows: [[count]]} =
      query!(
        url,
        "SELECT count(*) FROM pg_class c JOIN pg_roles r ON r.oid = c.relowner WHERE r.rolname = current_user"
      )

    count
  end

  @doc "Runs `sql` on `url`'s database."
  def query!(url, sql, params \\ []) do
    {:ok, conn} = Postgrex.start_link(Ecto.Repo.Supervisor.parse_url(url))

    try do
      Postgrex.query!(conn, sql, params)
    after
      GenServer.stop(conn)
    end
  end

  defp admin!(url, sql) do
    url |> URI.parse() |> Map.put(:path, "/postgres") |> URI.to_string() |> query!(sql)
  end

  @doc "Starts a Repo of the fixture on `url` for the calling process only."
  def repo!(url, opts \\ []) do
    {:ok, pid} =
      ExUnit.Callbacks.start_supervised(
        {Repo, Keyword.merge([url: url, name: nil, pool_size: 2], opts)},
        id: make_ref()
      )

    Repo.put_dynamic_repo(pid)
    pid
  end
end

defmodule LagrangeApp.ReleaseFixture.Job do
  @moduledoc "A job of the release kit's fixture product, inserted while it runs offline."
  use Oban.Worker, queue: :default

  @impl Oban.Worker
  def perform(_job), do: :ok
end
