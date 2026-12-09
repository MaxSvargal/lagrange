defmodule LagrangeHost.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_host,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: false,
      compilers: [:boundary | Mix.compilers()],
      elixirc_paths: elixirc_paths(Mix.env()),
      deps: deps(),
      lockfile: lockfile(),
      deps_path: deps_path(),
      test_ignore_filters: [&String.starts_with?(&1, ["test/support/", "test/fixtures/"])],
      description:
        "Host provisioning and release tooling a product runs from its own data: Ansible roles, release scripts and mix host tasks.",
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
      {:lagrange_boundary, path: "../lagrange_boundary", runtime: false},
      {:gatehouse, path: "../gatehouse", only: :test},
      {:lagrange_test_kit, path: "../lagrange_test_kit", only: :test, optional: true},
      {:stream_data, "~> 1.0", only: :test},
      {:yaml_elixir, "~> 2.11"},
      {:req, "~> 0.5"},
      {:sbom, "~> 0.12", runtime: false},
      {:hex_core, "~> 0.22", runtime: false, override: true},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end
end
