defmodule Lagrange.Engine.Pipeline.Dsl.Tool do
  @moduledoc "A declared tool: its module and whether a run's model calls are served it."
  @moduledoc tier: :internal
  defstruct [:name, :implementation, :__spark_metadata__, mcp: false]

  @type t :: %__MODULE__{}
end
