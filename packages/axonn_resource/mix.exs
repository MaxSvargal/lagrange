defmodule AxonnResource.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_resource,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      consolidate_protocols: Mix.env() != :test,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      aliases: aliases(),
      lockfile: lockfile(),
      deps_path: deps_path(),
      description:
        "The Ash resource kernel: tenant isolation, state guards, operator access and the tenant scope.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib mix.exs README.md usage-rules.md usage-rules LICENSE)
      ],
      docs: docs()
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  def application, do: [extra_applications: [:logger]]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps_path do
    umbrella = Path.expand("../../deps", __DIR__)
    if File.dir?(umbrella), do: umbrella, else: "deps"
  end

  defp aliases do
    [cheat_sheets: ["spark.cheat_sheets --extensions Axonn.Resource,Axonn.Resource.Effects,Axonn.Resource.OperatorAccess,Axonn.Resource.TenantOwned,Axonn.Resource.Verification"]]
  end

  defp deps do
    [
      {:igniter, "~> 0.6", only: [:dev, :test], runtime: false},
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:axonn_test_kit, path: "../../packages/axonn_test_kit", only: :test},
      {:ash, "~> 3.0"},
      {:ash_postgres, "~> 2.0"},
      {:boundary, "~> 0.10", runtime: false},
      {:ash_state_machine, "~> 0.2", only: :test},
      {:picosat_elixir, "~> 0.2", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false, optional: true}
    ]
  end

  defp docs do
    [
      main: "readme",
      filter_modules: fn _module, meta -> meta[:tier] != :internal end,
      extras:
        ["README.md", "usage-rules.md"] ++
          Path.wildcard("usage-rules/*.md") ++ Path.wildcard("documentation/dsls/*.md"),
      groups_for_extras: ["Usage rules": ~r/usage-rules/, DSLs: ~r{documentation/dsls}],
      groups_for_modules: [
        Extension: &(&1[:tier] == :extension),
        "Tenant isolation": [
          Axonn.Resource,
          Axonn.Resource.Info,
          Axonn.Resource.TenantIsolation,
          Axonn.Resource.TenantOwned,
          Axonn.Resource.PlatformRepo,
          Axonn.Resource.Changes.TenantFromParent,
          Axonn.Resource.Changes.ReadParent
        ],
        Scope: [
          Axonn.Scope,
          Axonn.Scope.TenantSource,
          Axonn.Scope.Checks,
          Axonn.Scope.Checks.Granted,
          Axonn.Scope.Checks.OwnsParent
        ],
        "State guards": [Axonn.Resource.Changes.RequireState],
        "Operator access": [
          Axonn.Resource.OperatorAccess,
          Axonn.Resource.Changes.Audit,
          Axonn.Resource.Checks.ActorIsOperator,
          Axonn.Resource.Checks.RecentSecondFactor,
          Axonn.Resource.Validations.HouseWorkOnly
        ],
        Verification: [
          Axonn.Resource.Verification,
          Axonn.Resource.Verification.Info,
          Axonn.Resource.Verification.Ensure,
          Axonn.Resource.Verification.Ensure.Change,
          Axonn.Resource.Verification.Ensure.Preparation,
          Axonn.Resource.Verification.Outcomes,
          Axonn.Resource.Verification.Ensures,
          Axonn.Resource.Verification.State,
          Axonn.Resource.Verification.Transition,
          Axonn.Resource.Verification.Untested,
          Axonn.Verification.Runtime,
          Axonn.Verification.Recorder,
          Axonn.Verification.Recorder.Noop,
          Axonn.Verification.Violated
        ],
        Effects: [
          Axonn.Resource.Effects,
          Axonn.Resource.Effects.Info,
          Axonn.Resource.Effects.Declared,
          Axonn.Resource.Effect,
          Axonn.Resource.Effects.Outbox,
          Axonn.Resource.Effects.Changes.Record,
          Axonn.Resource.Effects.Check,
          Axonn.Resource.Effects.Testing,
          Axonn.Resource.Effects.Testing.Failed,
          Axonn.Resource.Binding
        ],
        Observability: [
          Axonn.Resource.Objectives,
          Axonn.Resource.Objectives.Slo,
          Axonn.Resource.Objectives.Funnel,
          Axonn.Resource.Objectives.EditOfRun,
          Axonn.Resource.Changes.ReportTenant,
          Axonn.Resource.Changes.RecordFunnelStep,
          Axonn.Resource.Span,
          Axonn.Resource.Feed
        ],
        Utilities: [
          Axonn.Resource.Actions.Prune,
          Axonn.AshOpts,
          Axonn.Checksum
        ],
        "Compile-time checks": ~r/\.(Verifiers|Transformers)\./
      ]
    ]
  end
end
