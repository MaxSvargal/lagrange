defmodule Lagrange.Engine.Pipeline.Dsl.Cause do
  @moduledoc "A declared terminal cause and its words."
  @moduledoc tier: :internal
  defstruct [:name, :label, :__spark_metadata__, description: "", shared?: false]

  @type t :: %__MODULE__{}
end
