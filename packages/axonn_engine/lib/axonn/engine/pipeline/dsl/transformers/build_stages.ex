defmodule Axonn.Engine.Pipeline.Dsl.Transformers.BuildStages do
  @moduledoc "Builds the `%Axonn.Engine.Pipeline.Stage{}` rows, the section `preflight` ahead of each stage's own and `:done` read as `:complete`."
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Axonn.Engine.Pipeline.Dsl.StageEntity
  alias Axonn.Engine.Pipeline.Stage
  alias Spark.Dsl.Transformer

  @impl Spark.Dsl.Transformer
  def transform(dsl) do
    shared = Transformer.get_option(dsl, [:pipeline], :preflight) || []

    stages =
      for %StageEntity{} = stage <- Transformer.get_entities(dsl, [:pipeline]) do
        %Stage{
          role: stage.role,
          pass: stage.pass,
          next: edge(stage.next),
          gate: stage.gate,
          asks: stage.asks,
          guard: stage.guard,
          opener: stage.opener,
          salvage: stage.salvage,
          after: stage.after,
          reply: stage.reply,
          executor: stage.executor,
          preconditions: stage.preconditions,
          preflight: shared ++ stage.preflight,
          effects: stage.effects,
          consumes: stage.consumes,
          produces: stage.produces,
          proposes: stage.proposes,
          ladder: stage.ladder
        }
      end

    {:ok, Transformer.persist(dsl, :stages, stages)}
  end

  defp edge(:done), do: :complete
  defp edge(next), do: next
end
