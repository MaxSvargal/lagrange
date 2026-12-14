defmodule Lagrange.Models.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_models,
      version: @version,
      elixir: "~> 1.18",
      compilers: [:boundary | Mix.compilers()],
      start_permanent: false,
      deps: deps(),
      deps_path: deps_path(),
      lockfile: lockfile(),
      description:
        "One table of each model's family, aliases, efforts, list prices and weekly-limit window.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib mix.exs README.md CHANGELOG.md LICENSE)
      ],
      docs: [
        main: "readme",
        extras: ["README.md", "CHANGELOG.md"],
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        groups_for_modules: [Extension: &(&1[:tier] == :extension)]
      ]
    ]
  end

  def application, do: [extra_applications: []]

  defp deps do
    [
      {:boundary, "~> 0.10", runtime: false},
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false, optional: true}
    ]
  end

  defp deps_path do
    umbrella = Path.expand("../../deps", __DIR__)
    if File.dir?(umbrella), do: umbrella, else: "deps"
  end

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end
end
