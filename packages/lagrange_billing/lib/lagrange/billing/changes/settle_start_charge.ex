defmodule Lagrange.Billing.Changes.SettleStartCharge do
  @moduledoc """
  Marks the checkout charge a new subscription was started from paid and
  links it to the subscription, then schedules its first renewal, in the
  start's transaction (`billing/FR-005`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Billing

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn changeset, subscription ->
      ref = Ash.Changeset.get_argument(changeset, :payment_ref)

      with {:ok, charge} <-
             Billing.subscription_charge_by_payment(subscription.provider, ref, authorize?: false),
           {:ok, _charge} <-
             Billing.settle_subscription_charge(
               charge,
               %{state: :paid, subscription_id: subscription.id},
               authorize?: false
             ),
           {:ok, _job} <- Billing.Subscriptions.schedule(subscription) do
        {:ok, subscription}
      end
    end)
  end
end
