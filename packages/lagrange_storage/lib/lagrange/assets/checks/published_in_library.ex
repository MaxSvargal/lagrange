defmodule Lagrange.Assets.Checks.PublishedInLibrary do
  @moduledoc """
  Admits a house-tenant asset that is published and not withdrawn, to any
  caller scoped to a tenant (`assets/FR-020`). With no house tenant, or no
  scope, it admits nothing.
  """
  @moduledoc tier: :internal
  use Ash.Policy.FilterCheck

  require Ash.Query

  @impl true
  def describe(_opts), do: "the asset is a published, unwithdrawn house asset"

  @impl true
  def filter(_actor, _context, _opts) do
    case house_tenant_id() do
      nil ->
        false

      house ->
        expr(
          not is_nil(^context(:tenant_id)) and tenant_id == ^house and
            not is_nil(published_at) and is_nil(withdrawn_at)
        )
    end
  end

  defp house_tenant_id do
    Lagrange.Tenancy.Tenant
    |> Ash.Query.filter(house? == true)
    |> Ash.Query.select([:id])
    |> Ash.read_one!(authorize?: false)
    |> case do
      nil -> nil
      tenant -> tenant.id
    end
  end
end
