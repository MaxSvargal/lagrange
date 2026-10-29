defmodule Lagrange.Billing.Changes.DeriveTenantPlan do
  @moduledoc """
  After a subscription's state is applied, re-derives the tenant's plan in
  the same transaction, then tells the tenant's open pages once it commits.
  A removed tenant has no plan to derive (`tenancy/FR-014`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> Ash.Changeset.after_action(fn _changeset, subscription ->
      case Lagrange.Tenancy.get_tenant(subscription.tenant_id,
             authorize?: false,
             not_found_error?: false
           ) do
        {:ok, nil} ->
          {:ok, subscription}

        {:ok, tenant} ->
          with {:ok, _tenant} <- Lagrange.Tenancy.derive_tenant_plan(tenant, authorize?: false),
               do: {:ok, subscription}

        error ->
          error
      end
    end)
    |> Ash.Changeset.after_transaction(fn
      _changeset, {:ok, subscription} ->
        Lagrange.Billing.broadcast(subscription.tenant_id)
        {:ok, subscription}

      _changeset, error ->
        error
    end)
  end
end
