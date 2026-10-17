defmodule AxonnEngineContract.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_engine_contract,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: false,
      deps: deps(),
      lockfile: lockfile(),
      description:
        "The contract a product writes against: the pipeline DSL and the behaviours " <>
          "its seam modules implement.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib mix.exs README.md usage-rules.md usage-rules LICENSE)
      ],
      docs: docs()
    ]
  end

  def application, do: []

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:spark, "~> 2.2"},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end

  defp docs do
    [
      main: "readme",
      extras: ["README.md", "usage-rules.md" | Path.wildcard("usage-rules/*.md")],
      groups_for_extras: ["Usage rules": ~r/usage-rules/],
      groups_for_modules: [
        Pipelines: [
          Axonn.Engine.Pipeline.Dsl,
          Axonn.Engine.Pipeline.Info,
          Axonn.Engine.Pipeline.Stage,
          Axonn.Engine.Artifacts.StageFields,
          Axonn.Engine.Declaration,
          Axonn.Engine.Executors.Model.Dsl,
          Axonn.Engine.Executors.Model.Info,
          Axonn.Engine.Executors.Model.RoleOptions
        ],
        Flows: [
          Axonn.Engine.Flow,
          Axonn.Engine.Flow.Info,
          Axonn.Engine.Flow.Step,
          Axonn.Engine.Flow.Context
        ],
        "Checks, tools and roles": [
          Axonn.Engine.Check,
          Axonn.Engine.Check.Context,
          Axonn.Engine.Check.Verdict,
          Axonn.Engine.Tool,
          Axonn.Engine.Tool.Context,
          Axonn.Engine.Roles.Role,
          Axonn.Engine.Invariant
        ],
        Seams: [
          Axonn.Engine.Lifecycle,
          Axonn.Engine.Restorable,
          Axonn.Engine.PromptSource,
          Axonn.Engine.ProfileSource,
          Axonn.Engine.Observer,
          Axonn.Engine.Observed
        ],
        "DSL entities": ~r/^Axonn\.Engine\.Pipeline\.Dsl\.(?!Verifiers|Transformers|Extension)/,
        "Compile-time checks": ~r/\.Dsl\.(Verifiers|Transformers|Extension)/
      ]
    ]
  end
end
