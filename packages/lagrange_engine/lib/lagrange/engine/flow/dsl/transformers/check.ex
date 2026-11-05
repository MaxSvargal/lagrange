defmodule Lagrange.Engine.Flow.Dsl.Transformers.Check do
  @moduledoc """
  Runs `Verifiers.StepsResolve` while a flow compiles, so a malformed flow
  raises there (`agents/FR-461`). A module not yet loaded is left to the
  verifier's own pass after compilation. A choice of the `settings` section
  without a default among its values fails here, naming the flow and the
  choice (`engine/FR-552`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Engine.Flow.Dsl.Choice
  alias Lagrange.Engine.Flow.Dsl.Transformers.BuildSteps
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.Support
  alias Lagrange.Engine.Flow.Dsl.Verifiers.StepsResolve

  @impl Spark.Dsl.Transformer
  def after?(BuildSteps), do: true
  def after?(_transformer), do: false

  @impl Spark.Dsl.Transformer
  def transform(dsl) do
    case StepsResolve.errors(dsl, :loaded) ++ choice_errors(dsl) do
      [] -> :ok
      [error | _rest] -> {:error, error}
    end
  end

  defp choice_errors(dsl) do
    flow = inspect(Spark.Dsl.Transformer.get_persisted(dsl, :module))

    for %Choice{} = choice <- Spark.Dsl.Transformer.get_entities(dsl, [:settings]),
        choice.default not in choice.values do
      Support.error(dsl, [:settings, choice.name], choice_message(flow, choice))
    end
  end

  defp choice_message(flow, %Choice{default: nil} = choice),
    do:
      "#{flow}: choice #{inspect(choice.name)} has no default; " <>
        "add `default:` naming one of #{inspect(choice.values)}"

  defp choice_message(flow, choice),
    do:
      "#{flow}: choice #{inspect(choice.name)} defaults to #{inspect(choice.default)}, " <>
        "which is not one of #{inspect(choice.values)}"
end
