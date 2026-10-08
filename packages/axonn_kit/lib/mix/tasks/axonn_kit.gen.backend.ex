if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.AxonnKit.Gen.Backend do
    @example "mix axonn_kit.gen.backend"
    @moduledoc """
    Gives an application its database: the Ash and AshPostgres dependencies,
    `<App>.Repo` reading the `AXONN_DB_*` environment, the `<App>.Content`
    domain, the repo in the supervision tree, and the test sandbox. An
    application that already has them is left as it is.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds the repo, the content domain and their configuration"

    use Igniter.Mix.Task

    @kit_dep ~s({:axonn_kit, path: "vendor/axonn_kit", only: [:dev, :test], runtime: false})

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :axonn_kit, example: @example}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      app = AxonnKit.app(igniter)
      repo = inspect(AxonnKit.repo(igniter))
      domain = inspect(AxonnKit.domain(igniter))

      igniter
      |> AxonnKit.insert(
        "mix.exs",
        "{:ash_postgres,",
        @kit_dep,
        @kit_dep <>
          ~s(,\n      {:ash, "~> 3.31"},\n      {:ash_postgres, "~> 2.12"},\n      {:ash_phoenix, "~> 2.3"})
      )
      |> AxonnKit.create_module(AxonnKit.repo(igniter), """
      defmodule #{repo} do
        @moduledoc "This application's connection to the database its sandbox owns."

        use AshPostgres.Repo, otp_app: :#{app}

        @impl true
        def installed_extensions, do: ["ash-functions"]

        @impl true
        def min_pg_version, do: %Version{major: 14, minor: 0, patch: 0}
      end
      """)
      |> AxonnKit.create_module(AxonnKit.domain(igniter), """
      defmodule #{domain} do
        @moduledoc "What this application stores."

        use Ash.Domain, otp_app: :#{app}

        resources do
        end
      end
      """)
      |> AxonnKit.insert(
        "config/config.exs",
        "ecto_repos:",
        ~S|import_config "#{config_env()}.exs"|,
        """
        config :#{app}, ecto_repos: [#{repo}]
        config :#{app}, ash_domains: [#{domain}]
        config :ash, default_string_length_count: :codepoints

        import_config "\#{config_env()}.exs"\
        """
      )
      |> runtime(app, repo)
      |> AxonnKit.insert(
        "config/test.exs",
        "Ecto.Adapters.SQL.Sandbox",
        ~r/^config :phoenix_test/m,
        "config :#{app}, #{repo}, pool: Ecto.Adapters.SQL.Sandbox\n\nconfig :phoenix_test"
      )
      |> AxonnKit.insert(
        "lib/#{app}/application.ex",
        "#{repo},",
        "{Phoenix.PubSub,",
        "#{repo},\n      {Phoenix.PubSub,"
      )
      |> AxonnKit.insert(
        "test/test_helper.exs",
        "Ecto.Migrator",
        ~r/\A/,
        """
        Ecto.Migrator.run(#{repo}, :up, all: true, log: false)
        Ecto.Adapters.SQL.Sandbox.mode(#{repo}, :manual)

        """
      )
      |> AxonnKit.create_once("priv/repo/migrations/.gitkeep", "")
    end

    defp runtime(igniter, app, repo) do
      block = """

      db_host = System.fetch_env!("AXONN_DB_HOST")

      db_address =
        if String.starts_with?(db_host, "/"),
          do: [socket_dir: db_host],
          else: [hostname: db_host]

      config :#{app}, #{repo},
        db_address ++
          [
            port: String.to_integer(System.fetch_env!("AXONN_DB_PORT")),
            database: System.fetch_env!("AXONN_DB_NAME"),
            username: System.fetch_env!("AXONN_DB_USER"),
            password: System.fetch_env!("AXONN_DB_PASSWORD"),
            pool_size: 5
          ]
      """

      igniter
      |> AxonnKit.create_once("config/runtime.exs", "import Config\n")
      |> AxonnKit.append("config/runtime.exs", "#{repo},", block)
    end
  end
end
