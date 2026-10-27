defmodule Lagrange.Engine.Pipeline.Dsl.Verifiers.ArtifactsFlow do
  @moduledoc """
  Every artifact type a stage consumes is available when the stage runs:
  supplied at admission, or produced by an earlier stage or by the gate an
  earlier stage opens (`agents/FR-400`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Engine.Pipeline.Dsl.StageEntity
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.Support
  alias Lagrange.Engine.Pipeline.Info
  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl), do: dsl |> errors(:compiled) |> Support.verdict()

  @spec errors(map(), Support.mode()) :: [Spark.Error.DslError.t()]
  def errors(dsl, mode) do
    case Support.engine_artifacts(dsl, mode) do
      :unknown -> []
      engine -> walk(dsl, engine)
    end
  end

  defp walk(dsl, engine) do
    artifacts = Info.artifacts(dsl)
    declared = Enum.map(artifacts, & &1.name)
    supplied = for artifact <- artifacts, artifact.supplied, do: artifact.name
    gates = Support.gate_produces(dsl)
    stages = for %StageEntity{} = stage <- Verifier.get_entities(dsl, [:pipeline]), do: stage

    {errors, _available} =
      Enum.reduce(stages, {[], MapSet.new(engine ++ supplied)}, fn stage, {errors, available} ->
        missing =
          for name <- stage.consumes,
              name in declared,
              not MapSet.member?(available, name),
              do: missing_error(dsl, stage, name)

        produced = stage.produces ++ Map.get(gates, stage.gate, [])
        {errors ++ missing, MapSet.union(available, MapSet.new(produced))}
      end)

    errors
  end

  defp missing_error(dsl, stage, name) do
    Support.error(
      dsl,
      [:pipeline, :stage, stage.role],
      "stage #{Support.name({stage.role, stage.pass})} consumes artifact #{inspect(name)}, which no earlier stage or gate produces and admission does not supply"
    )
  end
end
