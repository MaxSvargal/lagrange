defmodule Lagrange.Engine.Pipeline.Dsl.Gate.Choice do
  @moduledoc "A pick among options a gate reads from the run (`agents/FR-453`)."
  @moduledoc tier: :internal
  defstruct [
    :name,
    :label,
    :from,
    :default,
    :__spark_metadata__,
    many?: false,
    optional?: false
  ]

  @type t :: %__MODULE__{}
end
