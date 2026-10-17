defmodule Axonn.Product.Kind do
  @moduledoc "A declared guidance kind (`platform/FR-035`)."
  defstruct [:name, __spark_metadata__: nil]
  @type t :: %__MODULE__{name: atom()}
end
