defmodule Lagrange.Billing.Changes.Renew do
  @moduledoc """
  Applies what the provider answered for the subscription's renewal charge
  (`billing/FR-004`, `FR-006`): paid moves the period on, onto the plan
  the charge paid for, or ends a subscription set to cancel; declined makes
  it past due with the next attempt from `PaymentProviders.Renewal.retry_at/3`;
  a charge awaiting the customer's confirmation keeps its link until the
  grace period ends; past that, unpaid, it ends. Then schedules the next
  renewal.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Query

  alias Lagrange.Billing.{Subscriptions, SubscriptionCharge}
  alias PaymentProviders.Renewal

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> Ash.Changeset.before_action(fn changeset ->
      subscription = changeset.data
      now = DateTime.utc_now()

      if subscription.status in [:active, :past_due],
        do: apply_charge(changeset, charge(subscription), now),
        else: changeset
    end)
    |> Ash.Changeset.after_action(fn _changeset, subscription ->
      case Subscriptions.schedule(subscription) do
        {:error, error} -> {:error, error}
        _scheduled -> {:ok, subscription}
      end
    end)
  end

  defp charge(subscription) do
    period_start = subscription.current_period_end

    SubscriptionCharge
    |> Ash.Query.filter(
      subscription_id == ^subscription.id and kind == :renewal and period_start == ^period_start and
        (state == :paid or
           (attempt == ^subscription.renewal_attempt and string_starts_with(key, "sub-")))
    )
    |> Ash.Query.sort(paid_at: :asc_nils_last, attempt: :desc)
    |> Ash.Query.limit(1)
    |> Ash.Query.set_tenant(subscription.tenant_id)
    |> Ash.read_one!(authorize?: false)
  end

  defp apply_charge(changeset, %SubscriptionCharge{state: :paid} = charge, _now) do
    subscription = changeset.data

    if subscription.cancel_at_period_end do
      changeset
      |> Ash.Changeset.force_change_attribute(:status, :canceled)
      |> cleared()
    else
      period_start = subscription.current_period_end

      changeset
      |> Ash.Changeset.force_change_attributes(%{
        status: :active,
        current_period_start: period_start,
        current_period_end: Subscriptions.next_period_end(period_start),
        renewal_attempt: 1,
        plan_id: charge.plan_id || subscription.plan_id
      })
      |> cleared()
    end
  end

  defp apply_charge(changeset, %SubscriptionCharge{state: :declined} = charge, now) do
    subscription = changeset.data
    period_end = subscription.current_period_end

    if lapsed?(period_end, now) do
      Ash.Changeset.force_change_attribute(changeset, :status, :canceled)
    else
      Ash.Changeset.force_change_attributes(changeset, %{
        status: :past_due,
        renewal_attempt: subscription.renewal_attempt + 1,
        retry_at: Renewal.retry_at(subscription.renewal_attempt, now, period_end),
        action_url: nil,
        failure_reason: charge.reason || "declined"
      })
    end
  end

  defp apply_charge(changeset, %SubscriptionCharge{state: :requires_action} = charge, now) do
    period_end = changeset.data.current_period_end

    if lapsed?(period_end, now) do
      Ash.Changeset.force_change_attribute(changeset, :status, :canceled)
    else
      Ash.Changeset.force_change_attributes(changeset, %{
        status: :past_due,
        retry_at: Renewal.lapses_at(period_end),
        action_url: charge.action_url,
        failure_reason: "the payment needs your confirmation"
      })
    end
  end

  defp apply_charge(changeset, _pending_or_none, now) do
    if changeset.data.status == :past_due and lapsed?(changeset.data.current_period_end, now),
      do: Ash.Changeset.force_change_attribute(changeset, :status, :canceled),
      else: changeset
  end

  defp lapsed?(period_end, now),
    do: DateTime.compare(now, Renewal.lapses_at(period_end)) != :lt

  defp cleared(changeset) do
    Ash.Changeset.force_change_attributes(changeset, %{
      retry_at: nil,
      action_url: nil,
      failure_reason: nil
    })
  end
end
