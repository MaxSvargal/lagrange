defmodule Lagrange.Product.Provider do
  @moduledoc """
  A declared outside provider (`platform/FR-295`): the direction it carries,
  its `Lagrange.Integrations.Provider` adapter, and whether it is a stub,
  offered in development and test only (`platform/FR-289`).
  """
  @moduledoc tier: :internal
  defstruct [:name, :direction, :adapter, stub?: false, __spark_metadata__: nil]

  @type t :: %__MODULE__{name: atom(), direction: atom(), adapter: module(), stub?: boolean()}
end
