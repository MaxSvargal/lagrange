defmodule LagrangeModelAccess.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_model_access,
      version: @version,
      test_ignore_filters: ["test/shares.exs"],
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      aliases: [test: "test --no-start"],
      lockfile: lockfile(),
      description:
        "Lagrange model access: the model CLI and driver, tiers, pins, providers, tenant keys and consumption.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib mix.exs README.md usage-rules.md usage-rules LICENSE)
      ],
      docs: docs()
    ]
  end

  def application,
    do: [
      extra_applications: [:logger],
      env: [
        ash_domains: [Lagrange.ModelAccess],
        lagrange_extensions: [default: [Lagrange.ModelAccess.Extension]],
        lagrange_encapsulates: [ExSandbox, AshSandbox]
      ]
    ]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp docs do
    [
      main: "readme",
      filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
      extras: ["README.md", "usage-rules.md" | Path.wildcard("usage-rules/*.md")],
      groups_for_extras: ["Usage rules": ~r/usage-rules/],
      groups_for_modules: [
        Extension: &(&1[:tier] == :extension),
        Domain: [
          Lagrange.ModelAccess,
          Lagrange.ModelAccess.CredentialProblem,
          Lagrange.ModelAccess.Credential,
          Lagrange.ModelAccess.Tier,
          Lagrange.ModelAccess.PlanCap,
          Lagrange.ModelAccess.ImageModel,
          Lagrange.ModelAccess.Changes.Validate
        ],
        "Engine ports": [
          Lagrange.ModelAccess.EngineHarness,
          Lagrange.ModelAccess.EngineHarness.Offline,
          Lagrange.ModelAccess.EngineModels
        ],
        "Delegated CLI": [~r/^Lagrange\.ModelAccess\.Cli/],
        Backend: [
          Lagrange.ModelAccess.Backend,
          Lagrange.ModelAccess.Backend.Availability,
          Lagrange.ModelAccess.Backend.Refusal
        ],
        Models: [
          Lagrange.ModelAccess.Catalog,
          Lagrange.ModelAccess.Pins,
          Lagrange.ModelAccess.Bounds,
          Lagrange.ModelAccess.Providers,
          Lagrange.ModelAccess.Seed
        ],
        "Funding and metering": [
          Lagrange.ModelAccess.Funding,
          Lagrange.ModelAccess.Consumption,
          Lagrange.ModelAccess.Usage,
          Lagrange.ModelAccess.InvocationIdentity
        ],
        Images: [~r/^Lagrange\.ModelAccess\.Images/],
        Runtime: [Lagrange.ModelAccess.Supervisor, Lagrange.ModelAccess.Config]
      ]
    ]
  end

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:lagrange_test_kit, path: "../../packages/lagrange_test_kit", only: :test},
      {:lagrange_observability, path: "../lagrange_observability", only: :test, env: Mix.env()},
      {:lagrange_engine, path: "../lagrange_engine", env: Mix.env()},
      {:lagrange_kernel, path: "../lagrange_kernel", env: Mix.env()},
      {:lagrange_billing, path: "../lagrange_billing", env: Mix.env()},
      {:lagrange_storage, path: "../lagrange_storage", env: Mix.env()},
      {:lagrange_resource, path: "../lagrange_resource", env: Mix.env()},
      {:req, "~> 0.5"},
      {:telemetry, "~> 1.0"},
      {:boundary, "~> 0.10", runtime: false},
      {:lagrange_boundary, path: "../lagrange_boundary", runtime: false},
      {:igniter, "~> 0.6", optional: true},
      {:ash, "~> 3.0"},
      {:picosat_elixir, "~> 0.2"},
      {:ash_postgres, "~> 2.0"},
      {:ash_state_machine, "~> 0.2"},
      {:ash_sandbox, github: "FoundryStack/ash_sandbox", tag: "v0.2.1"},
      {:ex_sandbox, github: "FoundryStack/ex_sandbox", tag: "v1.14.1", override: true},
      {:phoenix_pubsub, "~> 2.1"},
      {:jason, "~> 1.2"},
      {:muontrap, path: "../vendor/muontrap", override: true},
      {:thousand_island, "~> 1.5"}
    ]
  end
end
