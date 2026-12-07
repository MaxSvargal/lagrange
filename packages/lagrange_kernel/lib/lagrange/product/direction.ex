defmodule Lagrange.Product.Direction do
  @moduledoc """
  A kind of outside exchange, as `:sms`, and the `Lagrange.Integrations.Direction`
  adapter that validates its messages (`platform/FR-295`). A direction is
  delivered to by `Lagrange.Integrations.deliver/4` or, with `use: :call`,
  its providers are called through `Lagrange.Integrations.use/4`
  (`platform/FR-362`).
  """
  @moduledoc tier: :internal
  defstruct [:name, :adapter, use: :deliver, __spark_metadata__: nil]

  @type t :: %__MODULE__{name: atom(), adapter: module() | nil, use: :deliver | :call}
end
