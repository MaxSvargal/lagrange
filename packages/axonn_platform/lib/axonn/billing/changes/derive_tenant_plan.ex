defmodule Axonn.Billing.Changes.DeriveTenantPlan do
  @moduledoc """
  After a subscription's state is applied, re-derives the tenant's plan in
  the same transaction, then tells the tenant's open pages once it commits.
  """
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> Ash.Changeset.after_action(fn _changeset, subscription ->
      with {:ok, tenant} <- Axonn.Tenancy.get_tenant(subscription.tenant_id, authorize?: false),
           {:ok, _tenant} <- Axonn.Tenancy.derive_tenant_plan(tenant, authorize?: false) do
        {:ok, subscription}
      end
    end)
    |> Ash.Changeset.after_transaction(fn
      _changeset, {:ok, subscription} ->
        Axonn.Billing.broadcast(subscription.tenant_id)
        {:ok, subscription}

      _changeset, error ->
        error
    end)
  end
end
