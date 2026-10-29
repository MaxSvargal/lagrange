defmodule Lagrange.Billing.Workers.Renew do
  @moduledoc """
  One subscription's renewal at its due time (`billing/FR-004`). Unique on
  the subscription while waiting, so rescheduling moves the one job; the
  hourly `RenewalSweep` renews whatever a lost job left due.
  """
  @moduledoc tier: :internal
  use Oban.Worker,
    queue: :billing_events,
    max_attempts: 10,
    unique: [
      keys: [:subscription_id],
      period: :infinity,
      states: [:available, :scheduled, :retryable]
    ]

  alias Lagrange.Billing.{Subscription, Subscriptions}

  @spec schedule(Ash.UUID.t(), DateTime.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def schedule(subscription_id, at) do
    %{"subscription_id" => subscription_id}
    |> new(scheduled_at: at, replace: [scheduled: [:scheduled_at], available: [:scheduled_at]])
    |> Oban.insert()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"subscription_id" => id}}) do
    case Ash.get(Subscription, id, authorize?: false) do
      {:ok, subscription} ->
        with {:ok, _subscription} <- Subscriptions.renew(subscription), do: :ok

      {:error, _gone} ->
        :ok
    end
  end
end
