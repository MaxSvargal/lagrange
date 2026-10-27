defmodule Lagrange.Engine.Pipeline.Dsl.Transformers.Check do
  @moduledoc """
  Runs the pipeline verifiers while the declaration compiles, so a malformed
  one raises there. A hook module not yet loaded is left to the verifiers'
  own pass after compilation.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Engine.Pipeline.Dsl.Transformers.BuildStages
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers

  @checks [
    Verifiers.SuccessorsDeclared,
    Verifiers.RolesImplemented,
    Verifiers.HooksExist,
    Verifiers.ChecksDeclared,
    Verifiers.ArtifactsDeclared,
    Verifiers.ArtifactStorage,
    Verifiers.ArtifactsFlow,
    Verifiers.OneProducer,
    Verifiers.ExecutorsDeclared,
    Verifiers.ReuseEligible,
    Verifiers.CapabilitiesDeclared,
    Verifiers.GateAsks
  ]

  @impl Spark.Dsl.Transformer
  def after?(BuildStages), do: true
  def after?(_transformer), do: false

  @impl Spark.Dsl.Transformer
  def transform(dsl) do
    case Enum.flat_map(@checks, & &1.errors(dsl, :loaded)) do
      [] -> :ok
      [error | _rest] -> {:error, error}
    end
  end
end
