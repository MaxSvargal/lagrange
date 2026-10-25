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
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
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
      docs: [
        main: "readme",
        extras: ["README.md"],
        filter_modules: fn _module, meta -> meta[:tier] != :internal end,
        groups_for_modules: [Extension: &(&1[:tier] == :extension)]
      ]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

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
      {:boundary, "~> 0.10", runtime: false},
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:axonn_test_kit, path: "../../packages/axonn_test_kit", only: :test},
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
