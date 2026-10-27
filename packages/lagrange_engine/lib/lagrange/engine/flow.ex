defmodule Lagrange.Engine.Flow do
  @moduledoc """
  The DSL a product declares a long process in (`agents/FR-461`): the
  pipeline's sections, a `flow` section of steps, and the model executor's
  `model` section. `Lagrange.Engine.Flow.Info` reads the steps.
  """
  @moduledoc tier: :extension
  use Spark.Dsl,
    default_extensions: [
      extensions: [
        Lagrange.Engine.Pipeline.Dsl.Extension,
        Lagrange.Engine.Flow.Dsl.Extension,
        Lagrange.Engine.Executors.Model.Dsl,
        Lagrange.Engine.Flow.Observability
      ]
    ]
end
