defmodule Lagrange.Billing.Actions.RequestAtProvider do
  @moduledoc """
  An operator's plan change, cancellation or credit (`billing/FR-003`,
  `platform/FR-021`). The audit entry is written first, in the action's
  transaction, and its id keys the request. It goes through
  `Lagrange.Billing.Subscriptions` at once, so a declined charge is answered
  with its reason and leaves no entry. A subscription the platform does not
  own is refused.

  What the request needs is resolved first, so a plan with no price is
  refused before anything is written.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Actions.Implementation

  alias Lagrange.Billing
  alias Lagrange.Billing.Subscriptions
  alias Lagrange.Operators.Operator

  @impl true
  def run(input, _opts, context) do
    with {:ok, subscription} <-
           Billing.get_subscription(input.arguments.subscription_id, authorize?: false) do
      if Subscriptions.owned?(subscription),
        do: run_owned(input, context, subscription),
        else: {:error, "the subscription is not owned by the platform"}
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

  defp refusal(:pending),
    do: "the charge is waiting at the provider; the plan changes once it is paid"

  defp refusal(:mismatch), do: "the provider's payment does not match the charge"
  defp refusal(reason), do: reason

  defp audit(%Operator{} = operator, input, subscription) do
    %{
      operator_id: operator.id,
      action: to_string(input.action.name),
      target_type: inspect(Lagrange.Billing.Subscription),
      target_id: to_string(subscription.id),
      tenant_id: subscription.tenant_id,
      reason: input.arguments.reason
    }
    |> Lagrange.Operators.record_audit_event(authorize?: false)
    |> case do
      {:ok, entry} -> {:ok, entry.id}
      {:error, error} -> {:error, error}
    end
  end

  defp audit(_actor, _input, _subscription), do: {:ok, Ash.UUIDv7.generate()}
end
