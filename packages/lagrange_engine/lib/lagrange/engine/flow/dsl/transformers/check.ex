defmodule Lagrange.Engine.Flow.Dsl.Transformers.Check do
  @moduledoc """
  Runs `Verifiers.StepsResolve` while a flow compiles, so a malformed flow
  raises there (`agents/FR-461`). A module not yet loaded is left to the
  verifier's own pass after compilation.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Engine.Flow.Dsl.Transformers.BuildSteps
  alias Lagrange.Engine.Flow.Dsl.Verifiers.StepsResolve

  @impl Spark.Dsl.Transformer
  def after?(BuildSteps), do: true
  def after?(_transformer), do: false

  @impl Spark.Dsl.Transformer
  def transform(dsl) do
    case StepsResolve.errors(dsl, :loaded) do
      [] -> :ok
      [error | _rest] -> {:error, error}
    end
  end
end
