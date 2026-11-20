defmodule Lagrange.Product.Direction do
  @moduledoc """
  A kind of outside message, as `:sms`, and the `Lagrange.Integrations.Direction`
  adapter that validates it (`platform/FR-295`).
  """
  @moduledoc tier: :internal
  defstruct [:name, :adapter, __spark_metadata__: nil]

  @type t :: %__MODULE__{name: atom(), adapter: module()}
end
