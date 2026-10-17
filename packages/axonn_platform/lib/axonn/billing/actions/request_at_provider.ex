defmodule Axonn.Billing.Actions.RequestAtProvider do
  @moduledoc """
  Records an operator's plan change, cancellation or credit as the
  subscription's `request_at_provider` effect (`platform/FR-021`). Only the
  audit entry and the effect run are written locally; the subscription mirror
  moves when the provider's event lands.

  What the request needs is resolved first, so a plan with no price is
  refused before anything is written. The entry and the run share the
  action's transaction, and the entry's id is the run's key, which the
  provider receives as its idempotency key on every attempt.
  """
  use Ash.Resource.Actions.Implementation

  alias Axonn.Billing
  alias Axonn.Operators.Operator
  alias Axonn.Resource.Effects

  @impl true
  def run(input, _opts, context) do
    with {:ok, provider} <- provider(),
         {:ok, subscription} <-
           Billing.get_subscription(input.arguments.subscription_id, authorize?: false),
         {:ok, payload} <- payload(input.action.name, provider, subscription, input.arguments),
         {:ok, key} <- audit(context.actor, input, subscription),
         {:ok, _recorded} <-
           Effects.enqueue(subscription, :request_at_provider, input.action.name,
             key: key,
             payload: payload
           ) do
      :ok
    end
  end

  defp provider do
    case Billing.provider() do
      nil -> {:error, "billing is not configured"}
      provider -> {:ok, provider}
    end
  end

  defp payload(:request_plan_change, provider, subscription, %{plan_id: plan_id}) do
    with {:ok, plan} <- Billing.get_plan(plan_id, authorize?: false),
         {:ok, refs} <- refs(plan, provider) do
      {:ok, %{call: "change_plan", ref: subscription.subscription_ref, refs: refs}}
    end
  end

  defp payload(:request_cancel, _provider, subscription, _arguments),
    do: {:ok, %{call: "cancel", ref: subscription.subscription_ref}}

  defp payload(:request_credit, _provider, subscription, %{amount: amount}) do
    with {:ok, account} <- Billing.account_for(subscription.tenant_id) do
      {:ok, %{call: "credit", ref: account.customer_ref, amount: amount}}
    end
  end

  defp refs(plan, provider) do
    case get_in(plan.provider_refs, [provider.key()]) do
      %{"price" => price} = refs when is_binary(price) -> {:ok, refs}
      _none -> {:error, "plan #{plan.key} has no price at #{provider.key()}"}
    end
  end

  defp audit(%Operator{} = operator, input, subscription) do
    %{
      operator_id: operator.id,
      action: to_string(input.action.name),
      target_type: inspect(Axonn.Billing.Subscription),
      target_id: to_string(subscription.id),
      tenant_id: subscription.tenant_id,
      reason: input.arguments.reason
    }
    |> Axonn.Operators.record_audit_event(authorize?: false)
    |> case do
      {:ok, entry} -> {:ok, entry.id}
      {:error, error} -> {:error, error}
    end
  end

  defp audit(_actor, _input, _subscription), do: {:ok, Ash.UUIDv7.generate()}
end
