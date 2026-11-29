defmodule LagrangeTestKitWeb.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_test_kit_web,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      aliases: [test: "test --no-start"],
      lockfile: lockfile(),
      deps_path: deps_path(),
      description:
        "The web test kits of a Lagrange product: journeys, derived surface suites and signed-out route examples.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib test_kit mix.exs README.md usage-rules.md LICENSE)
      ],
      docs: [
        main: "readme",
        extras: ["README.md"],
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        groups_for_modules: [Extension: &(&1[:tier] == :extension)]
      ]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp elixirc_paths(:test), do: ["lib", "test_kit" | suite(["test/support"])]
  defp elixirc_paths(_env), do: ["lib"]

  defp suite(paths) do
    top = Mix.Project.project_file()

    if is_nil(top) or Path.dirname(Path.dirname(top)) == Path.dirname(__DIR__),
      do: paths,
      else: []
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
      {:boundary, "~> 0.10", runtime: false},
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:lagrange_test_kit, path: "../../packages/lagrange_test_kit", only: :test},
      {:lagrange_engine, path: "../lagrange_engine", env: Mix.env()},
      {:lagrange_resource, path: "../lagrange_resource", env: Mix.env()},
      {:lagrange_kernel, path: "../lagrange_kernel", env: Mix.env(), only: :test, optional: true},
      {:lagrange_billing,
       path: "../lagrange_billing", env: Mix.env(), only: :test, optional: true},
      {:lagrange_storage,
       path: "../lagrange_storage", env: Mix.env(), only: :test, optional: true},
      {:phoenix, "~> 1.8.7"},
      {:phoenix_live_view, "~> 1.2"},
      {:lazy_html, ">= 0.1.0"},
      {:gettext, "~> 1.0"},
      {:stream_data, "~> 1.0"},
      {:ash_authentication_phoenix, "~> 2.0", only: :test},
      {:assent, "~> 0.3.2", only: :test, override: true},
      {:phoenix_test, "~> 0.12", only: :test, runtime: false},
      {:phoenix_test_playwright, "~> 0.17", only: :test, runtime: false}
    ]
  end
end
