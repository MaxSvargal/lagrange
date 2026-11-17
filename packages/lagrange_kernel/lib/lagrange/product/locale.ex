defmodule Lagrange.Product.Locale do
  @moduledoc "A declared language besides English, with its name in itself and in English (`platform/FR-035`)."
  @moduledoc tier: :internal
  defstruct [:code, :name, :english, __spark_metadata__: nil]
  @type t :: %__MODULE__{code: atom(), name: String.t(), english: String.t()}
end
