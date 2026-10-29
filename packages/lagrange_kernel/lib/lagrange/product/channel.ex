defmodule Lagrange.Product.Channel do
  @moduledoc "A declared notification channel and its adapter (`platform/FR-035`)."
  @moduledoc tier: :internal
  defstruct [:name, :adapter, __spark_metadata__: nil]
  @type t :: %__MODULE__{name: atom(), adapter: module()}
end
