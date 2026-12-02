defmodule LagrangeBrowser.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_browser,
      version: @version,
      test_ignore_filters: ["test/shares.exs"],
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      lockfile: lockfile(),
      deps_path: deps_path(),
      description:
        "Sandboxed Chromium: page renders, template captures and the guarded egress proxy.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv mix.exs README.md usage-rules.md LICENSE)
      ],
      docs: [
        main: "readme",
        extras: ["README.md"],
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        groups_for_modules: [Extension: &(&1[:tier] == :extension)]
      ]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  def application,
    do: [extra_applications: [:logger, :crypto], env: [lagrange_encapsulates: [ExSandbox]]]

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
      {:lagrange_boundary, path: "../lagrange_boundary", runtime: false},
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:lagrange_site, path: "../lagrange_site", env: Mix.env()},
      {:ex_sandbox, github: "FoundryStack/ex_sandbox", tag: "v1.14.1", override: true},
      {:thousand_island, "~> 1.5"},
      {:jason, "~> 1.2"},
      {:lazy_html, "~> 0.1"},
      {:stream_data, "~> 1.0", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false, optional: true}
    ]
  end
end
