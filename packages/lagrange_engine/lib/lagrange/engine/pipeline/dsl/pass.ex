defmodule Lagrange.Engine.Pipeline.Dsl.Pass do
  @moduledoc "A declared pass of a role that runs more than once."
  @moduledoc tier: :internal
  defstruct [:name, :label, :__spark_metadata__, description: "", shared?: false]

  @type t :: %__MODULE__{}
end
