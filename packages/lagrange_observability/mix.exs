defmodule LagrangeObservability.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_observability,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      aliases: [test: "test --no-start"],
      lockfile: lockfile(),
      description:
        "Lagrange observability: telemetry from declarations, metrics, rollups, alert rules, the Ash tracer, health sweep and funnel events.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib mix.exs README.md usage-rules.md LICENSE)
      ],
      docs: [
        main: "readme",
        extras: ["README.md"],
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        groups_for_modules: [Extension: &(&1[:tier] == :extension)]
      ]
    ]
  end

  def application,
    do: [
      extra_applications: [:logger],
      env: [
        ash_domains: [Lagrange.Observability],
        lagrange_extensions: [always: [Lagrange.Observability.Kernel]]
      ]
    ]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:lagrange_test_kit, path: "../../packages/lagrange_test_kit", only: :test},
      {:lagrange_resource, path: "../lagrange_resource", env: Mix.env()},
      {:lagrange_engine, path: "../lagrange_engine", env: Mix.env()},
      {:lagrange_kernel, path: "../lagrange_kernel", env: Mix.env()},
      {:lagrange_billing, path: "../lagrange_billing", env: Mix.env()},
      {:lagrange_storage, path: "../lagrange_storage", env: Mix.env()},
      {:boundary, "~> 0.10", runtime: false},
      {:lagrange_boundary, path: "../lagrange_boundary", runtime: false},
      {:ash, "~> 3.0"},
      {:picosat_elixir, "~> 0.2"},
      {:ash_postgres, "~> 2.0"},
      {:ash_oban, "~> 0.10"},
      {:oban, "~> 2.19"},
      {:plug, "~> 1.16"},
      {:swoosh, "~> 1.16"},
      {:telemetry, "~> 1.0"},
      {:telemetry_metrics, "~> 1.0"},
      {:telemetry_poller, "~> 1.0"}
    ]
  end
end
