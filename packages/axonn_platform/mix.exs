defmodule AxonnPlatform.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_platform,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      deps: deps(),
      aliases: aliases(),
      lockfile: lockfile(),
      description:
        "The Axonn platform: accounts, tenancy, billing, metering, operators, " <>
          "passkeys, storage, assets, mail and webhooks.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv mix.exs README.md usage-rules.md usage-rules LICENSE)
      ],
      docs: docs()
    ]
  end

  def application, do: [extra_applications: [:logger, :crypto]]

  defp elixirc_paths(:test), do: ["lib", "dev/standalone", "test/support"]
  defp elixirc_paths(:dev), do: ["lib", "dev/standalone"]
  defp elixirc_paths(_), do: ["lib"]

  defp aliases, do: [test: [&test_in_container/1]]

  # The shared test database is the app's: `axonn.test.container` starts the
  # Postgres and re-enters `mix test` in this directory with `AXONN_DB_HOST` set.
  defp test_in_container(args) do
    app = Path.expand("../../apps/axonn", __DIR__)

    case System.get_env("AXONN_DB_HOST") do
      nil ->
        app_step(app, ["axonn.test.container", "--suite-dir", __DIR__ | args])

      _server ->
        provision(app, System.get_env("AXONN_TEST_DB_FRESH"))
        Mix.Task.run("test", args)
    end
  end

  defp provision(_app, "ready"), do: :ok

  defp provision(app, "1"),
    do:
      app_step(app, ["do", "axonn.db.roles", "+", "ecto.migrate", "--quiet", "+", "axonn.db.own"])

  defp provision(app, _named_server),
    do:
      app_step(app, [
        "do",
        "axonn.db.preflight",
        "+",
        "ecto.create",
        "--quiet",
        "+",
        "ecto.migrate",
        "--quiet"
      ])

  defp app_step(app, args) do
    {_, status} =
      System.cmd("mix", args,
        cd: app,
        env: [{"MIX_ENV", "test"}],
        into: IO.binstream(:stdio, :line)
      )

    if status != 0, do: System.halt(status)
  end

  defp docs do
    [
      main: "readme",
      extras: ["README.md", "usage-rules.md" | Path.wildcard("usage-rules/*.md")],
      groups_for_extras: ["Usage rules": ~r/usage-rules/],
      groups_for_modules: [
        Product: ~r/^Axonn\.Product(\.(?!Verifiers\.|Transformers\.)|$)/,
        Platform: ~r/^Axonn\.Platform\./,
        Tenancy: ~r/^Axonn\.Tenancy(\.|$)/,
        Accounts: ~r/^Axonn\.Accounts(\.|$)/,
        Passkeys: ~r/^Axonn\.Passkeys(\.|$)/,
        Operators: ~r/^Axonn\.Operators(\.|$)/,
        Billing: ~r/^Axonn\.Billing(\.|$)/,
        Metering: ~r/^Axonn\.Metering(\.|$)/,
        Assets: ~r/^Axonn\.Assets(\.|$)/,
        Storage: ~r/^Axonn\.Storage\./,
        Effects: ~r/^Axonn\.Effects(\.|$)/,
        Webhooks: ~r/^Axonn\.Webhooks(\.|$)/,
        Verification: ~r/^Axonn\.Verification(\.|$)/,
        Mail: ~r/^Axonn\.Mailer(\.|$)/,
        HTTP: ~r/^Axonn\.Http(\.|$)/,
        Utilities: [
          Axonn.AdvisoryLock,
          Axonn.ChallengeToken,
          Axonn.Host,
          Axonn.Json,
          Axonn.Poll,
          Axonn.Secrets,
          Axonn.Slug
        ],
        "Compile-time checks": ~r/^Axonn\.Product\.(Verifiers|Transformers)\./
      ]
    ]
  end

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:axonn_resource, path: "../axonn_resource", env: Mix.env()},
      {:axonn_payments, path: "../../sdk/axonn_payments"},
      {:ash, "~> 3.0"},
      {:picosat_elixir, "~> 0.2"},
      {:ash_postgres, "~> 2.0"},
      {:ash_state_machine, "~> 0.2"},
      {:ash_oban, "~> 0.8"},
      {:ash_authentication, "~> 4.0"},
      {:ash_events, "~> 0.8"},
      {:bcrypt_elixir, "~> 3.0"},
      {:wax_, "~> 0.7"},
      {:nimble_totp, "~> 1.0"},
      {:oban, "~> 2.19"},
      {:ecto_sql, "~> 3.13"},
      {:postgrex, ">= 0.0.0"},
      {:phoenix_pubsub, "~> 2.1"},
      {:jason, "~> 1.2"},
      {:req, "~> 0.5"},
      {:req_s3, "~> 0.2"},
      {:swoosh, "~> 1.16"},
      {:multipart, "~> 0.4"},
      {:slugify, "~> 1.3"},
      {:yaml_elixir, "~> 2.11"},
      {:telemetry, "~> 1.0"}
    ]
  end
end
