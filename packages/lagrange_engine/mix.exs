defmodule LagrangeEngine.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_engine,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      test_ignore_filters: [
        ~r{promoted/(.*/)?support/},
        # Required by the tests beside it, or run alone with `mix run`.
        ~r{^test/promoted/.*/fixtures\.exs$},
        ~r{^test/bench/},
        "test/shares.exs"
      ],
      start_permanent: false,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      aliases: aliases(),
      lockfile: lockfile(),
      description:
        "The Lagrange engine: the pipeline DSL, the behaviours a product implements and the runtime.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib test_kit mix.exs README.md usage-rules.md usage-rules LICENSE)
      ],
      docs: docs()
    ]
  end

  def application,
    do: [
      extra_applications: [:logger],
      env:
        [
          ash_domains: [Lagrange.Engine],
          lagrange_extensions: [always: [Lagrange.Engine.Kernel]],
          spend_bound_consulters: %{
            run_budget: [Lagrange.Engine.Budget, Lagrange.Engine.Roles.Model],
            hard_limit: [Lagrange.Engine.Budget]
          },
          connection_holders: [{Lagrange.Engine.StageRunner, :config, [:concurrency]}]
        ] ++ given(Mix.env())
    ]

  defp given(:test) do
    generators = Lagrange.Engine.Test.Generators

    [
      lagrange_given: [
        project: {[:tenant, :scope], {generators, :given_project}},
        thread: {[:tenant, :scope, :project], {generators, :given_thread}},
        run: {[:tenant, :scope, :project, :thread], {generators, :given_run}}
      ]
    ]
  end

  defp given(_env), do: []

  defp elixirc_paths(:test), do: ["lib", "test_kit", "dev/fakes" | suite(["test/support"])]
  defp elixirc_paths(:dev), do: ["lib", "dev/fakes"]
  defp elixirc_paths(_), do: ["lib"]

  defp suite(paths) do
    top = Mix.Project.project_file()

    if is_nil(top) or Path.dirname(Path.dirname(top)) == Path.dirname(__DIR__),
      do: paths,
      else: []
  end

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp aliases do
    [
      test: "test --no-start",
      cheat_sheets: [
        "spark.cheat_sheets --extensions Lagrange.Deliverables.Dsl,Lagrange.Engine.Executors.Model.Dsl,Lagrange.Engine.Flow.Dsl.Extension,Lagrange.Engine.Flow.Observability,Lagrange.Engine.Pipeline.Dsl.Extension"
      ]
    ]
  end

  defp deps do
    [
      {:igniter, "~> 0.6", optional: true, runtime: false},
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:lagrange_test_kit, path: "../../packages/lagrange_test_kit", only: :test, optional: true},
      {:lagrange_resource, path: "../lagrange_resource", env: Mix.env()},
      {:lagrange_kernel, path: "../lagrange_kernel", env: Mix.env(), only: :test, optional: true},
      {:lagrange_billing,
       path: "../lagrange_billing", env: Mix.env(), only: :test, optional: true},
      {:lagrange_storage,
       path: "../lagrange_storage", env: Mix.env(), only: :test, optional: true},
      {:spark, "~> 2.2"},
      {:boundary, "~> 0.10", runtime: false},
      {:lagrange_boundary, path: "../lagrange_boundary", runtime: false},
      {:ash, "~> 3.0"},
      {:picosat_elixir, "~> 0.2"},
      {:ash_postgres, "~> 2.0"},
      {:ash_state_machine, "~> 0.2"},
      {:ash_oban, "~> 0.10"},
      {:ash_json_api, "~> 1.4"},
      # `ash_json_api` compiles `AshJsonApi.OpenApi`, which its POST handling calls, only with this.
      {:open_api_spex, "~> 3.16"},
      {:oban, "~> 2.19"},
      {:phoenix_pubsub, "~> 2.1"},
      {:jason, "~> 1.2"},
      {:req, "~> 0.5"},
      {:solid, "~> 1.3"},
      {:yaml_elixir, "~> 2.11"},
      {:stream_data, "~> 1.0"},
      {:telemetry, "~> 1.0"},
      {:opentelemetry_api, "~> 1.5"},
      {:opentelemetry, "~> 1.7"},
      {:opentelemetry_process_propagator, "~> 0.3"},
      {:opentelemetry_ash, "~> 0.1.4"},
      {:opentelemetry_ecto, "~> 1.2"},
      {:opentelemetry_oban, "~> 1.2"}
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
        Pipelines: [
          Lagrange.Engine.Pipeline.Info,
          Lagrange.Engine.Pipeline.Stage,
          Lagrange.Engine.Artifacts.StageFields,
          Lagrange.Engine.Declaration,
          Lagrange.Engine.Executors.Model.Dsl,
          Lagrange.Engine.Executors.Model.Info,
          Lagrange.Engine.Executors.Model.RoleOptions
        ],
        Flows: [
          Lagrange.Engine.Flow,
          Lagrange.Engine.Flow.Info,
          Lagrange.Engine.Flow.Step,
          Lagrange.Engine.Flow.Context
        ],
        "Checks, tools and roles": [
          Lagrange.Engine.Check,
          Lagrange.Engine.Check.Context,
          Lagrange.Engine.Check.Verdict,
          Lagrange.Engine.Tool,
          Lagrange.Engine.Tool.Context,
          Lagrange.Engine.Roles.Role,
          Lagrange.Engine.Invariant
        ],
        Seams: [
          Lagrange.Engine.Lifecycle,
          Lagrange.Engine.Restorable,
          Lagrange.Engine.PromptSource,
          Lagrange.Engine.ProfileSource,
          Lagrange.Engine.Observer,
          Lagrange.Engine.Observed
        ],
        "DSL entities":
          ~r/^Lagrange\.Engine\.Pipeline\.Dsl\.(?!Verifiers|Transformers|Extension)/,
        "Compile-time checks": ~r/\.Dsl\.(Verifiers|Transformers|Extension)/
      ]
    ]
  end
end
