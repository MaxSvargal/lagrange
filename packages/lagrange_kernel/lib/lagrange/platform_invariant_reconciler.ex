defmodule Lagrange.Platform.InvariantReconciler do
  @moduledoc """
  Reconciles every resource that declares an invariant, once per active
  tenant and once for the rows no tenant holds (`platform/FR-219`).
  """
  @moduledoc tier: :internal
  use Oban.Worker, queue: :maintenance, max_attempts: 3

  alias Lagrange.Resource.Invariants.{Info, Reconcile}

  @impl Oban.Worker
  def perform(_job) do
    resources =
      for domain <- Lagrange.Config.ash_domains(),
          resource <- Ash.Domain.Info.resources(domain),
          Info.invariants(resource) != [],
          do: resource

    if resources != [] do
      for tenant <- [nil | Lagrange.Tenancy.ListActiveTenants.list_tenants([])],
          resource <- resources,
          do: Reconcile.run(resource, tenant)
    end

    :ok
  end
end
