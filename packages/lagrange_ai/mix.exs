defmodule LagrangeAi.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_ai,
      version: @version,
      test_ignore_filters: ["test/shares.exs"],
      elixir: "~> 1.17",
      start_permanent: false,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      lockfile: lockfile(),
      description:
        "A chat and an assistant for a Lagrange application, answering through the platform's AI gateway.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv mix.exs README.md usage-rules.md LICENSE)
      ],
      docs: [
        main: "readme",
        extras: ["README.md", "usage-rules.md"],
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        groups_for_modules: [Extension: &(&1[:tier] == :extension)]
      ]
    ]
  end

  def application, do: [mod: {LagrangeAi.Application, []}, extra_applications: [:logger]]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:boundary, "~> 0.10", runtime: false},
      {:lagrange_boundary, path: "../lagrange_boundary", runtime: false},
      {:gatehouse, path: "../gatehouse", only: :test},
      {:req, "~> 0.5"},
      {:plug, "~> 1.15"},
      {:jason, "~> 1.4"},
      {:igniter, "~> 0.6", optional: true},
      {:lagrange_gen, path: "../lagrange_gen", runtime: false, optional: true},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end
end
