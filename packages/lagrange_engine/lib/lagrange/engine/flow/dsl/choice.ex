defmodule Lagrange.Engine.Flow.Dsl.Choice do
  @moduledoc "A choice among a flow's coded variants and its code default (`engine/FR-552`)."
  @moduledoc tier: :internal
  defstruct [:name, :values, :default, :label, :description, __spark_metadata__: nil]

  @type t :: %__MODULE__{}
end
