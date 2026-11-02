defmodule Lagrange.Product.Departure do
  @moduledoc "A place the product departs from the standard shape, and why (`platform/FR-093`)."
  @moduledoc tier: :internal
  defstruct [:subject, :reason, __spark_metadata__: nil]
  @type t :: %__MODULE__{subject: atom(), reason: String.t()}
end
