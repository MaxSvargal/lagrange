defmodule Gatehouse.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :gatehouse,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: false,
      consolidate_protocols: Mix.env() != :test,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      lockfile: lockfile(),
      test_ignore_filters: [
        &String.starts_with?(&1, ["test/support/", "test/fixtures/"]),
        "test/shares.exs"
      ],
      description:
        "Gates for a Mix project: steps with needs, diff scope and fix plans, test selection, mutation runs and source rules.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv mix.exs README.md usage-rules.md CHANGELOG.md LICENSE)
      ],
      docs: [
        main: "readme",
        extras: ["README.md", "usage-rules.md", "CHANGELOG.md"],
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        groups_for_modules: [Extension: &(&1[:tier] == :extension)]
      ]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:boundary, "~> 0.10", runtime: false},
      {:lagrange_boundary, path: "../lagrange_boundary", runtime: false},
      {:gatehouse_seat, path: "../gatehouse_seat"},
      {:yaml_elixir, "~> 2.11"},
      {:igniter, "~> 0.6", only: [:dev, :test], runtime: false},
      {:ash, "~> 3.0", only: :test},
      {:stream_data, "~> 1.0", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end
end
