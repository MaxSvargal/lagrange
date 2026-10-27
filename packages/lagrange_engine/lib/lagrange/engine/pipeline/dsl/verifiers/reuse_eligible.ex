defmodule Lagrange.Engine.Pipeline.Dsl.Verifiers.ReuseEligible do
  @moduledoc """
  A type declares `reuse :by_key` only where a repeat cannot differ
  (`engine/FR-405`): stored inline or as an object, produced by a
  deterministic executor, from a stage with no gate, ask, opener or after
  check that produces no recorded type that is never reused.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Engine.Pipeline.Dsl.Artifact
  alias Lagrange.Engine.Pipeline.Dsl.StageEntity
  alias Lagrange.Engine.Pipeline.Dsl.Tool
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.Support
  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl), do: dsl |> errors(:compiled) |> Support.verdict()

  @spec errors(map(), Support.mode()) :: [Spark.Error.DslError.t()]
  def errors(dsl, mode) do
    artifacts =
      for %Artifact{} = artifact <- Verifier.get_entities(dsl, [:artifacts]), do: artifact

    by_name = Map.new(artifacts, &{&1.name, &1})

    tools =
      for %Tool{} = tool <- Verifier.get_entities(dsl, [:tools]), into: %{}, do: {tool.name, tool}

    stages = for %StageEntity{} = stage <- Verifier.get_entities(dsl, [:pipeline]), do: stage

    for %Artifact{reuse: :by_key} = artifact <- artifacts,
        message <-
          storage(artifact) ++
            Enum.flat_map(
              Enum.filter(stages, &(artifact.name in &1.produces)),
              &stage(&1, artifact, by_name, tools, mode)
            ) do
      Support.error(
        dsl,
        [:artifacts, :artifact, artifact.name],
        "artifact #{inspect(artifact.name)}: reuse :by_key #{message}"
      )
    end
  end

  defp storage(%Artifact{stored: stored}) when stored in [:inline, :object], do: []

  defp storage(%Artifact{stored: {:record, _resource}}),
    do: ["cannot be stored as a record: a product row belongs to one project"]

  defp storage(%Artifact{stored: stored}),
    do: ["needs stored :inline or :object, not #{inspect(stored)}"]

  defp stage(%StageEntity{} = stage, artifact, by_name, tools, mode) do
    named = "stage #{Support.name({stage.role, stage.pass})}"

    executor(stage, named, tools, mode) ++
      person(stage, named) ++ siblings(stage, named, artifact, by_name)
  end

  defp executor(%StageEntity{executor: {:tool, name}}, named, tools, mode) do
    with %Tool{implementation: module} <- Map.get(tools, name),
         :yes <- Support.available(module, mode),
         false <- Lagrange.Engine.Tool.deterministic?(module) do
      ["but #{named} runs tool #{inspect(name)}, which is not deterministic"]
    else
      _deterministic_or_unknown -> []
    end
  end

  defp executor(%StageEntity{}, named, _tools, _mode),
    do: ["but #{named} runs the model harness, which is not deterministic"]

  defp person(%StageEntity{} = stage, named) do
    for {option, set?} <- [
          gate: stage.gate != nil,
          asks: stage.asks != nil,
          opener: stage.opener != nil,
          after: stage.after != []
        ],
        set? do
      "but #{named} declares #{option}: a person or a check is part of its result"
    end
  end

  defp siblings(%StageEntity{produces: produces}, named, artifact, by_name) do
    for type <- produces,
        type != artifact.name,
        %Artifact{reuse: :never, stored: stored} <- [Map.get(by_name, type)],
        stored != :unrecorded do
      "but #{named} also produces #{inspect(type)}, which is never reused"
    end
  end
end
