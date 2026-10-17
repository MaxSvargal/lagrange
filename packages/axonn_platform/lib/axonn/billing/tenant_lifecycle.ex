defmodule Axonn.Billing.TenantLifecycle do
  @moduledoc """
  Billing's part of a tenant's lifecycle (`platform/FR-013`): the plan of a
  live subscription, ending subscriptions at offboarding, and refusing to
  finalize while the provider has not confirmed them canceled
  (`tenancy/FR-010`, `tenancy/FR-014`).
  """
  @behaviour Axonn.Tenancy.Lifecycle

  alias Axonn.Billing
  alias Axonn.Billing.Workers.EndSubscriptions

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

  @impl true
  def offboarded(tenant) do
    if is_nil(Billing.provider()) do
      :ok
    else
      case Billing.unended_subscriptions!(tenant.id, authorize?: false) do
        [] ->
          :ok

        [first | _] ->
          {:refuse,
           "subscription #{first.subscription_ref} is #{first.status} at the provider; " <>
             "cancellation was requested, and finalizing can be repeated once the provider confirms it"}
      end
    end
  end
end
