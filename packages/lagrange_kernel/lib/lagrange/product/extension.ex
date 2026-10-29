defmodule Lagrange.Product.Extension do
  @moduledoc "A registered `Lagrange.Extension` and the options its children start with (`platform/FR-072`)."
  @moduledoc tier: :internal
  defstruct [:module, options: [], __spark_metadata__: nil]
  @type t :: %__MODULE__{module: module(), options: keyword()}
end
