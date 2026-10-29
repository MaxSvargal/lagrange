defmodule Lagrange.Product.Meter do
  @moduledoc "A declared meter (`platform/FR-035`)."
  defstruct [:name, :unit, __spark_metadata__: nil]
  @type t :: %__MODULE__{name: atom(), unit: atom()}
end
