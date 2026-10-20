defmodule AxonnTestKitWeb.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_test_kit_web,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      deps: deps(),
      aliases: aliases(),
      lockfile: lockfile(),
      deps_path: deps_path(),
      description:
        "The web test kits of an Axonn product: journeys, derived surface suites and " <>
          "signed-out route examples, compiled under the test env only.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib mix.exs README.md LICENSE)
      ],
      docs: [main: "readme", extras: ["README.md"]]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp aliases, do: [test: [&test_in_container/1]]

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

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps_path do
    umbrella = Path.expand("../../deps", __DIR__)
    if File.dir?(umbrella), do: umbrella, else: "deps"
  end

  defp deps do
    [
      {:axonn_test_kit, path: "../../sdk/axonn_test_kit", only: :test},
      {:axonn_engine, path: "../axonn_engine", env: Mix.env()},
      {:axonn_platform, path: "../axonn_platform", env: Mix.env(), only: :test},
      {:phoenix, "~> 1.8.7"},
      {:phoenix_live_view, "~> 1.2"},
      {:lazy_html, ">= 0.1.0"},
      {:gettext, "~> 1.0"},
      {:stream_data, "~> 1.0"},
      {:phoenix_test, "~> 0.12", only: :test, runtime: false},
      {:phoenix_test_playwright, "~> 0.17", only: :test, runtime: false}
    ]
  end
end
