defmodule Lagrange.Product.Subject do
  @moduledoc "A declared notification subject (`platform/FR-035`)."
  @moduledoc tier: :internal
  defstruct [:name, :sender, default: false, urgent?: false, __spark_metadata__: nil]
  @type t :: %__MODULE__{name: atom(), sender: module(), default: boolean(), urgent?: boolean()}
end
