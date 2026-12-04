defmodule LagrangeResource.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_resource,
      version: @version,
      test_ignore_filters: ["test/shares.exs"],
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
        files: ~w(lib test_kit mix.exs README.md usage-rules.md usage-rules LICENSE)
      ],
      docs: docs()
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test_kit" | suite(["test/support"])]
  defp elixirc_paths(_), do: ["lib"]

  defp suite(paths) do
    top = Mix.Project.project_file()

    if is_nil(top) or Path.dirname(Path.dirname(top)) == Path.dirname(__DIR__),
      do: paths,
      else: []
  end

  # `mix fix` of a product runs each of these (`verification/FR-1245`).
  def application,
    do: [extra_applications: [:logger], env: [gatehouse_fixes: ["lagrange.golden.write"]]]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps_path do
    umbrella = Path.expand("../../deps", __DIR__)
    if File.dir?(umbrella), do: umbrella, else: "deps"
  end

  defp aliases do
    [
      cheat_sheets: [
        "spark.cheat_sheets --extensions Lagrange.Resource,Lagrange.Resource.Effects,Lagrange.Resource.Invariants,Lagrange.Resource.OperatorAccess,Lagrange.Resource.Secrets,Lagrange.Resource.TenantOwned,Lagrange.Resource.Verification"
      ]
    ]
  end

  defp deps do
    [
      {:igniter, "~> 0.6", optional: true, runtime: false},
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:lagrange_test_kit, path: "../../packages/lagrange_test_kit", only: :test, optional: true},
      {:ash, "~> 3.0"},
      {:spark, "~> 2.2"},
      {:ash_postgres, "~> 2.0"},
      {:boundary, "~> 0.10", runtime: false},
      {:lagrange_boundary, path: "../lagrange_boundary", runtime: false},
      {:ash_state_machine, "~> 0.2", only: :test},
      {:picosat_elixir, "~> 0.2", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false, optional: true}
    ]
  end

  defp docs do
    [
      main: "readme",
      filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
      extras:
        ["README.md", "usage-rules.md"] ++
          Path.wildcard("usage-rules/*.md") ++ Path.wildcard("documentation/dsls/*.md"),
      groups_for_extras: ["Usage rules": ~r/usage-rules/, DSLs: ~r{documentation/dsls}],
      groups_for_modules: [
        Extension: &(&1[:tier] == :extension),
        "Tenant isolation": [
          Lagrange.Resource,
          Lagrange.Resource.Info,
          Lagrange.Resource.TenantIsolation,
          Lagrange.Resource.TenantOwned,
          Lagrange.Resource.PlatformRepo,
          Lagrange.Resource.Changes.TenantFromParent,
          Lagrange.Resource.Changes.ReadParent
        ],
        Scope: [
          Lagrange.Scope,
          Lagrange.Scope.TenantSource,
          Lagrange.Scope.Checks,
          Lagrange.Scope.Checks.Granted,
          Lagrange.Scope.Checks.OwnsParent
        ],
        "State guards": [Lagrange.Resource.Changes.RequireState],
        "Operator access": [
          Lagrange.Resource.OperatorAccess,
          Lagrange.Resource.Changes.Audit,
          Lagrange.Resource.Checks.ActorIsOperator,
          Lagrange.Resource.Checks.RecentSecondFactor,
          Lagrange.Resource.Validations.HouseWorkOnly
        ],
        Verification: [
          Lagrange.Resource.Verification,
          Lagrange.Resource.Verification.Info,
          Lagrange.Resource.Verification.Ensure,
          Lagrange.Resource.Verification.Ensure.Change,
          Lagrange.Resource.Verification.Ensure.Preparation,
          Lagrange.Resource.Verification.Outcomes,
          Lagrange.Resource.Verification.Ensures,
          Lagrange.Resource.Verification.State,
          Lagrange.Resource.Verification.Transition,
          Lagrange.Resource.Verification.Untested,
          Lagrange.Verification.Runtime,
          Lagrange.Verification.Recorder,
          Lagrange.Verification.Recorder.Noop,
          Lagrange.Verification.Violated
        ],
        Effects: [
          Lagrange.Resource.Effects,
          Lagrange.Resource.Effects.Info,
          Lagrange.Resource.Effects.Declared,
          Lagrange.Resource.Effect,
          Lagrange.Resource.Effects.Outbox,
          Lagrange.Resource.Effects.Changes.Record,
          Lagrange.Resource.Effects.Check,
          Lagrange.Resource.Effects.Testing,
          Lagrange.Resource.Effects.Testing.Failed,
          Lagrange.Resource.Binding
        ],
        Invariants: [
          Lagrange.Resource.Invariants,
          Lagrange.Resource.Invariants.Info,
          Lagrange.Resource.Invariants.Invariant,
          Lagrange.Resource.Invariants.Issue,
          Lagrange.Resource.Invariants.Reconcile,
          Lagrange.Resource.Invariants.Scan,
          Lagrange.Resource.Invariants.Sink
        ],
        Observability: [
          Lagrange.Resource.Objectives,
          Lagrange.Resource.Objectives.Slo,
          Lagrange.Resource.Objectives.Funnel,
          Lagrange.Resource.Objectives.EditOfRun,
          Lagrange.Resource.Changes.ReportTenant,
          Lagrange.Resource.Changes.RecordFunnelStep,
          Lagrange.Resource.Span,
          Lagrange.Resource.Feed
        ],
        Utilities: [
          Lagrange.Resource.Actions.Prune,
          Lagrange.AshOpts,
          Lagrange.Checksum
        ],
        "Compile-time checks": ~r/\.(Verifiers|Transformers)\./
      ]
    ]
  end
end
