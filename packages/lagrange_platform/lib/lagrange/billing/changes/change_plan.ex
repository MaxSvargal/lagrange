defmodule Lagrange.Billing.Changes.ChangePlan do
  @moduledoc """
  Moves the subscription to `plan_id` when the move costs nothing or its
  prorated charge for this period is paid (`billing/FR-003`); otherwise the
  plan stays and the action fails.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Query

  alias Lagrange.Billing
  alias Lagrange.Billing.{Subscriptions, SubscriptionCharge}

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      subscription = Ash.load!(changeset.data, :plan, authorize?: false)
      plan_id = Ash.Changeset.get_argument(changeset, :plan_id)

      with {:ok, plan} <- Billing.get_plan(plan_id, authorize?: false),
           true <-
             Subscriptions.upgrade_amount(subscription, plan, DateTime.utc_now()) == 0 or
               paid?(subscription, plan) do
        Ash.Changeset.force_change_attribute(changeset, :plan_id, plan.id)
      else
        _unpaid ->
          Ash.Changeset.add_error(changeset,
            field: :plan_id,
            message: "the plan change is not paid"
          )
      end
    end)
  end

  defp paid?(subscription, plan) do
    period_start = subscription.current_period_start

    SubscriptionCharge
    |> Ash.Query.filter(
      subscription_id == ^subscription.id and kind == :plan_change and plan_id == ^plan.id and
        period_start == ^period_start and state == :paid
    )
    |> Ash.Query.set_tenant(subscription.tenant_id)
    |> Ash.exists?(authorize?: false)
  end
end
