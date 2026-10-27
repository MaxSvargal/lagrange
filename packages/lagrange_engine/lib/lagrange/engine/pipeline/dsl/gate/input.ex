defmodule Lagrange.Engine.Pipeline.Dsl.Gate.Input do
  @moduledoc "A typed value a gate asks for (`agents/FR-453`)."
  @moduledoc tier: :internal
  defstruct [
    :name,
    :type,
    :label,
    :default,
    :__spark_metadata__,
    constraints: [],
    optional?: false
  ]

  @type t :: %__MODULE__{}
end
