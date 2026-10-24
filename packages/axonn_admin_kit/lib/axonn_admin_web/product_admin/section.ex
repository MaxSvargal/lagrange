defmodule AxonnAdminWeb.ProductAdmin.Section do
  @moduledoc "A product's declared run page section (`admin-console/FR-059`)."
  defstruct [:name, :module, __spark_metadata__: nil]
  @type t :: %__MODULE__{name: atom(), module: module()}
end
