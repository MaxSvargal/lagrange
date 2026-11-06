defmodule Lagrange.Billing.TenantLifecycle do
  @moduledoc """
  Billing's part of a tenant's lifecycle (`platform/FR-013`): the plan of a
  live subscription, and ending subscriptions at offboarding
  (`tenancy/FR-010`, `tenancy/FR-014`).
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Tenancy.Lifecycle

  alias Lagrange.Billing
  alias Lagrange.Billing.Workers.EndSubscriptions

  @live [:active, :past_due, :trialing]

  @impl true
  def plan(tenant) do
    if Billing.enabled?() do
      case Billing.current_subscription(tenant.id) do
        %{status: status, plan: %{tier: tier}} when status in @live -> {:ok, tier}
        _none -> {:ok, :free}
      end
    else
      :none
    end
  end

  @impl true
  def offboarding(tenant) do
    case EndSubscriptions.enqueue(tenant.id) do
      {:ok, _job} -> :ok
      {:error, error} -> {:error, error}
    end
  end
end
