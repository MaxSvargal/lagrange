defmodule Axonn.Engine.Pipeline.Dsl do
  @moduledoc """
  The DSL a product declares its pipeline in (`agents/FR-392`): a flow whose
  stages read as model or tool steps (`agents/FR-461`). The build refuses a
  declaration whose successors, roles or hooks do not resolve;
  `Axonn.Engine.Pipeline.Info` reads it.
  """
  @moduledoc tier: :extension
  use Spark.Dsl,
    default_extensions: [
      extensions: [
        Axonn.Engine.Pipeline.Dsl.Extension,
        Axonn.Engine.Flow.Dsl.Extension,
        Axonn.Engine.Executors.Model.Dsl
      ]
    ]
end
