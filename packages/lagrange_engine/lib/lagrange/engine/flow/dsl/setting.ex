defmodule Lagrange.Engine.Flow.Dsl.Setting do
  @moduledoc "A typed key of a flow's `settings` section and its code default (`engine/FR-552`)."
  @moduledoc tier: :internal
  defstruct [
    :name,
    :type,
    :default,
    :label,
    :description,
    constraints: [],
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{}
end
