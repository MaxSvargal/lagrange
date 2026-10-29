defmodule Lagrange.Metering.Checks.TotalsForOwnTenant do
  @moduledoc """
  Admits `ConsumptionRecord.period_totals` when the tenant it totals is the
  caller's scope. A generic action takes no filter, so the
  read policy's `tenant_ref == ^context(:tenant_id)` is restated here against
  the argument.
  """
  @moduledoc tier: :internal
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "the totalled tenant is the caller's tenant"

  @impl true
  def match?(_actor, %{subject: %Ash.ActionInput{} = input} = context, _opts) do
    tenant_id = Map.get(input.context, :tenant_id) || context[:tenant]
    tenant_id != nil and to_string(tenant_id) == input.arguments[:tenant_ref]
  end

  def match?(_actor, _context, _opts), do: false
end
