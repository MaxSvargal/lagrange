defmodule Lagrange.Engine.Pipeline.Dsl.Layer do
  @moduledoc "A profile layer a pipeline adds, its scope and the layer it follows (`engine/FR-428`)."
  @moduledoc tier: :internal
  defstruct [:name, :scope, :after, :__spark_metadata__]

  @type t :: %__MODULE__{}
end
