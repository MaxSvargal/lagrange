defmodule LagrangeAdminWeb.ProductAdmin.Preview do
  @moduledoc "A product's declared prompt preview (`admin-console/FR-059`)."
  @moduledoc tier: :internal
  defstruct [:prefix, :module, __spark_metadata__: nil]
  @type t :: %__MODULE__{prefix: String.t(), module: module()}
end
