defmodule LagrangeAdminWeb.ProductAdmin.Page do
  @moduledoc "A product's declared admin page (`admin-console/FR-059`)."
  @moduledoc tier: :internal
  defstruct [
    :path,
    :label,
    :icon,
    :group,
    :live_resource,
    only: [:index],
    nav?: true,
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          path: String.t(),
          label: String.t(),
          icon: String.t(),
          group: atom() | nil,
          live_resource: module() | nil,
          only: [atom()],
          nav?: boolean()
        }
end
