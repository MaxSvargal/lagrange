defmodule Lagrange.Engine.Pipeline.Dsl.Verifiers.ArtifactsDeclared do
  @moduledoc """
  Every artifact type a stage or gate names is declared, and no pipeline
  declares a type the engine already names (`agents/FR-400`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Engine.Pipeline.Dsl.Gate
  alias Lagrange.Engine.Pipeline.Dsl.StageEntity
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.Support
  alias Lagrange.Engine.Pipeline.Info
  alias Spark.Dsl.Verifier

  @impl Spark.Dsl.Verifier
  def verify(dsl), do: dsl |> errors(:compiled) |> Support.verdict()

  @spec errors(map(), Support.mode()) :: [Spark.Error.DslError.t()]
  def errors(dsl, mode) do
    own = for artifact <- Info.artifacts(dsl), do: artifact.name

    case Support.engine_artifacts(dsl, mode) do
      :unknown -> []
      engine -> collisions(dsl, own, engine) ++ undeclared(dsl, own ++ engine)
    end
  end

  defp collisions(dsl, own, engine) do
    for name <- own, name in engine do
      Support.error(
        dsl,
        [:artifacts, :artifact, name],
        "artifact #{inspect(name)} is a type the engine declares; name it otherwise"
      )
    end
  end

  defp undeclared(dsl, known) do
    stages =
      for %StageEntity{} = stage <- Verifier.get_entities(dsl, [:pipeline]),
          key <- [:consumes, :produces, :proposes],
          name <- Map.fetch!(stage, key),
          name not in known do
        Support.error(
          dsl,
          [:pipeline, :stage, stage.role],
          "stage #{Support.name({stage.role, stage.pass})}: #{key} names artifact #{inspect(name)}, which is not declared"
        )
      end

    gates =
      for %Gate{name: gate, produces: produces} <- Verifier.get_entities(dsl, [:gates]),
          name <- produces,
          name not in known do
        Support.error(
          dsl,
          [:gates, :gate, gate],
          "gate #{inspect(gate)}: produces names artifact #{inspect(name)}, which is not declared"
        )
      end

    stages ++ gates
  end
end
