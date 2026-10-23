defmodule Axonn.Engine.Test.PlatformTenants do
  @moduledoc """
  `Axonn.Engine.Tenants` over the platform package's tenancy and operators,
  for the data case's tests, whose tenants are platform rows. A failed run's
  notice goes to the tenants fake, which records it.
  """
  @behaviour Axonn.Engine.Tenants

  require Ash.Query

  alias Axonn.Tenancy
  alias Axonn.Tenancy.Tenant

  @impl true
  def fetch(id), do: Tenancy.get_tenant(id, authorize?: false)

  @impl true
  def fetch!(id, fields),
    do: Tenancy.get_tenant!(id, authorize?: false, query: [select: fields])

  @impl true
  def active, do: Tenancy.ListActiveTenants.list_tenants([])

  @impl true
  def active?(id) do
    Tenant
    |> Ash.Query.filter(id == ^id and state == :active)
    |> Ash.exists?(authorize?: false)
  end

  @impl true
  def house_tenant_id do
    Tenant
    |> Ash.Query.filter(house? == true)
    |> Ash.Query.select([:id])
    |> Ash.read_one!(authorize?: false)
    |> case do
      nil -> nil
      tenant -> tenant.id
    end
  end

  @impl true
  def ensure(id, name) do
    case Ash.get(Tenant, id, authorize?: false) do
      {:ok, tenant} -> tenant.id
      {:error, _missing} -> Ash.Seed.seed!(Tenant, %{id: id, name: name, state: :active}).id
    end
  end

  @impl true
  def operator(id), do: Ash.get(Axonn.Operators.Operator, id, authorize?: false)

  @impl true
  def operator_by_email(email),
    do: Axonn.Operators.get_operator_by_email(email, authorize?: false)

  @impl true
  defdelegate notify_run_failure(failure), to: Axonn.Engine.Tenants.Fake
end
