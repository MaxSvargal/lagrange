defmodule Lagrange.Engine.Pipeline.Dsl do
  @moduledoc """
  The DSL a product declares its pipeline in (`agents/FR-392`): a flow whose
  stages read as model or tool steps (`agents/FR-461`). The build refuses a
  declaration whose successors, roles or hooks do not resolve;
  `Lagrange.Engine.Pipeline.Info` reads it.
  """
  @moduledoc tier: :extension
  use Spark.Dsl,
    default_extensions: [
      extensions: [
        Lagrange.Engine.Pipeline.Dsl.Extension,
        Lagrange.Engine.Flow.Dsl.Extension,
        Lagrange.Engine.Executors.Model.Dsl
      ]
    ]
end
