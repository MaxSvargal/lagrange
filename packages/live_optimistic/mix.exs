defmodule LiveOptimistic.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :live_optimistic,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: false,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      lockfile: lockfile(),
      deps_path: deps_path(),
      description:
        "Draws a LiveView press at once, paints visited locations from a client cache and opens them offline; the server owns state.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib assets mix.exs README.md LICENSE)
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
      {:phoenix_live_view, "~> 1.2"},
      {:boundary, "~> 0.10", runtime: false},
      {:lagrange_boundary, path: "../lagrange_boundary", runtime: false},
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false, optional: true}
    ]
  end
end
