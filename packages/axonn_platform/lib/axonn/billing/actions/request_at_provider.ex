defmodule Axonn.Billing.Actions.RequestAtProvider do
  @moduledoc """
  An operator's plan change, cancellation or credit (`billing/FR-003`,
  `platform/FR-021`). The audit entry is written first, in the action's
  transaction, and its id keys the request. A subscription the platform owns
  goes through `Axonn.Billing.Subscriptions` at once, so a declined charge
  is answered with its reason and leaves no entry; one a provider still owns
  is recorded as the `request_at_provider` effect.

  What the request needs is resolved first, so a plan with no price is
  refused before anything is written.
  """
  use Ash.Resource.Actions.Implementation

  alias Axonn.Billing
  alias Axonn.Billing.Subscriptions
  alias Axonn.Operators.Operator
  alias Axonn.Resource.Effects

  @impl true
  def run(input, _opts, context) do
    with {:ok, subscription} <-
           Billing.get_subscription(input.arguments.subscription_id, authorize?: false) do
      if Subscriptions.owned?(subscription),
        do: run_owned(input, context, subscription),
        else: run_at_provider(input, context, subscription)
    end
  end

  defp run_owned(input, context, subscription) do
    with {:ok, request} <- owned_request(input.action.name, subscription, input.arguments),
         {:ok, key} <- audit(context.actor, input, subscription) do
      case owned(request, subscription, key) do
        {:ok, _done} -> :ok
        {:error, reason} -> {:error, refusal(reason)}
      end
    end
  end

  defp owned_request(:request_plan_change, subscription, %{plan_id: plan_id}) do
    with {:ok, plan} <- Billing.get_plan(plan_id, authorize?: false) do
      if Billing.Plan.price(plan, subscription.currency),
        do: {:ok, {:change_plan, plan}},
        else: {:error, "plan #{plan.key} has no price in #{subscription.currency}"}
    end
  end

  defp owned_request(:request_cancel, _subscription, _arguments), do: {:ok, :cancel}

  defp owned_request(:request_credit, _subscription, %{amount: amount}),
    do: {:ok, {:credit, amount}}

  defp owned({:change_plan, plan}, subscription, key),
    do: Subscriptions.change_plan(subscription, plan, DateTime.utc_now(), key: key)

  defp owned(:cancel, subscription, _key), do: Subscriptions.cancel(subscription)

  defp owned({:credit, amount}, subscription, key),
    do: Subscriptions.credit(subscription, amount, key)

  defp refusal({:declined, reason}), do: "the charge was declined: #{reason}"

  defp refusal({:requires_action, _url}),
    do: "the charge needs the customer's confirmation; ask them to change the plan in settings"

  defp refusal(:pending), do: "the charge is waiting at the provider; the plan changes once it is paid"
  defp refusal(:mismatch), do: "the provider's payment does not match the charge"
  defp refusal(reason), do: reason

  defp run_at_provider(input, context, subscription) do
    with {:ok, provider} <- provider(),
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
