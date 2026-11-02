defmodule Lagrange.Engine.Run.Preparations.OnlyThePassTenant do
  @moduledoc """
  Narrows a read to the runs of the tenant it was made for, when it was made
  for one.

  `Run` is not multitenant, but its `oban` block fans each trigger out once
  per tenant holding work, and `Gate` is: a relationship `exists` inside a pass
  is filtered to the pass's tenant while the runs around it are not. A run parked
  on an open gate, read by another tenant's `:stranded` pass, would see no open
  gate and be stranded. Scoping runs to the pass's tenant makes the two halves of
  the filter agree. A read with no tenant (an operator's, or a trigger listing its tenants) is left
  alone.

  The tenant is read in a `before_action` hook, not at preparation: AshOban's
  scheduler calls `set_tenant/2` after `for_read/4` while its worker sets it
  first, so only a hook sees the same tenant in both.
  """
  @moduledoc tier: :internal

  use Ash.Resource.Preparation

  require Ash.Query

  @impl true
  def prepare(query, _opts, _context) do
    Ash.Query.before_action(query, &only_the_pass_tenant/1)
  end

  defp only_the_pass_tenant(%Ash.Query{tenant: nil} = query), do: query

  defp only_the_pass_tenant(%Ash.Query{tenant: tenant} = query) do
    tenant_id = Ash.ToTenant.to_tenant(tenant, query.resource)
    Ash.Query.filter(query, tenant_id == ^tenant_id)
  end
end
