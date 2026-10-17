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
      deps: deps(),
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

  defp deps do
    [
      {:ash, "~> 3.0"},
      {:ash_postgres, "~> 2.0"},
      {:ash_state_machine, "~> 0.2", only: :test},
      {:picosat_elixir, "~> 0.2", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false, optional: true}
    ]
  end

  defp docs do
    [
      main: "readme",
      extras: ["README.md", "usage-rules.md" | Path.wildcard("usage-rules/*.md")],
      groups_for_extras: ["Usage rules": ~r/usage-rules/],
      groups_for_modules: [
        "Tenant isolation": [
          Axonn.Resource,
          Axonn.Resource.Info,
          Axonn.Resource.TenantIsolation,
          Axonn.Resource.PlatformRepo,
          Axonn.Resource.Changes.TenantFromParent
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
          Axonn.Verification.Runtime,
          Axonn.Verification.Recorder,
          Axonn.Verification.Recorder.Noop,
          Axonn.Verification.Violated
        ],
        "Compile-time checks": ~r/\.(Verifiers|Transformers)\./
      ]
    ]
  end
end
