defmodule Lagrange.Product.Source do
  @moduledoc "A declared inbound webhook source (`platform/FR-035`)."
  @moduledoc tier: :internal
  defstruct [:name, :verifier, __spark_metadata__: nil]
  @type t :: %__MODULE__{name: atom(), verifier: module()}
end
