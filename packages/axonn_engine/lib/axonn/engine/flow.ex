defmodule Axonn.Engine.Flow do
  @moduledoc """
  The DSL a product declares a long process in (`agents/FR-461`): the
  pipeline's sections, a `flow` section of steps, and the model executor's
  `model` section. `Axonn.Engine.Flow.Info` reads the steps.
  """
  @moduledoc tier: :extension
  use Spark.Dsl,
    default_extensions: [
      extensions: [
        Axonn.Engine.Pipeline.Dsl.Extension,
        Axonn.Engine.Flow.Dsl.Extension,
        Axonn.Engine.Executors.Model.Dsl,
        Axonn.Engine.Flow.Observability
      ]
    ]
end
