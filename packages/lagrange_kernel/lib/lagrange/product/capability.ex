defmodule Lagrange.Product.Capability do
  @moduledoc "A declared capability whose processes, queues and routes the release holds (`platform/FR-037`)."
  @moduledoc tier: :internal
  defstruct [:name, __spark_metadata__: nil]
  @type t :: %__MODULE__{name: atom()}
end
