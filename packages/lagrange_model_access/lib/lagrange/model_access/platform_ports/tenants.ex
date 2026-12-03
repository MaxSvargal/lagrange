defmodule Lagrange.Platform.Ports.Tenants do
  @moduledoc """
  `Lagrange.Engine.Tenants` over `Lagrange.Tenancy`, `Lagrange.Operators` and
  `Lagrange.Accounts` (`engine/FR-442`, `platform/FR-053`). A run failure goes
  to the product's `hooks: [run_failure: module]`, whose `notify/1` queues
  the message; with none it is logged.
  """
  @moduledoc tier: :public

  use Boundary, top_level?: true, check: [in: false, out: false]
  @behaviour Lagrange.Engine.Tenants

  require Ash.Query
  require Logger

  alias Lagrange.Tenancy
  alias Lagrange.Tenancy.ListActiveTenants
  alias Lagrange.Tenancy.Tenant

  @impl true
  def fetch(id), do: Tenancy.get_tenant(id, authorize?: false)

  @impl true
  def fetch!(id, fields),
    do: Tenancy.get_tenant!(id, authorize?: false, query: [select: fields])

  @impl true
  def active, do: ListActiveTenants.list_tenants([])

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
  def operator(id), do: Ash.get(Lagrange.Operators.Operator, id, authorize?: false)

  @impl true
  def operator_by_email(email),
    do: Lagrange.Operators.get_operator_by_email(email, authorize?: false)

  @impl true
  def notify_run_failure(failure) do
    case Lagrange.Engine.Config.get(:hooks, [])[:run_failure] do
      nil ->
        Logger.warning("run #{failure.run_id} failed and no run_failure hook is configured")
        {:ok, :unnotified}

      notifier ->
        notifier.notify(failure)
    end
  end
end
