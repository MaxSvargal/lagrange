defmodule Axonn.Engine.Pipeline.Dsl do
  @moduledoc """
  The DSL a product declares its pipeline in (`agents/FR-392`). The build
  refuses a declaration whose successors, roles or hooks do not resolve;
  `Axonn.Engine.Pipeline.Info` reads it.
  """
  use Spark.Dsl, default_extensions: [extensions: [Axonn.Engine.Pipeline.Dsl.Extension]]
end
