defmodule LagrangeAdminWeb.TenantSection do
  @moduledoc """
  A product's paged section of the tenant page (`admin-console/FR-059`):
  `query/2` gives the query and the actor it is read as, `columns/0` each
  column's label and value. The page reads it a page at a time, as its own.
  """
  @moduledoc tier: :extension

  @callback title() :: String.t()
  @callback empty() :: String.t()
  @callback query(tenant :: struct(), operator :: struct()) :: {Ash.Query.t(), actor :: term()}
  @callback columns() :: [{String.t(), (struct() -> term())}]

  @doc "The names the tenant page's own sections take."
  @spec platform() :: [atom()]
  def platform, do: [:members, :invitations, :consumption, :events]
end
