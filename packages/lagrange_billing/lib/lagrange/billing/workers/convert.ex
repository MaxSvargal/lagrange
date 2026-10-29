defmodule Lagrange.Billing.Workers.Convert do
  @moduledoc """
  One provider-owned subscription's conversion (`billing/FR-021`), unique on
  the subscription; a rerun converts nothing twice.
  """
  @moduledoc tier: :internal
  use Oban.Worker,
    queue: :billing_events,
    max_attempts: 8,
    unique: [
      keys: [:subscription_id],
      period: :infinity,
      states: [:available, :scheduled, :retryable]
    ]

  alias Lagrange.Billing.{Conversion, Subscription}

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"subscription_id" => id}}) do
    case Ash.get(Subscription, id, authorize?: false) do
      {:ok, subscription} ->
        with {:ok, _converted} <- Conversion.convert(subscription), do: :ok

      {:error, _gone} ->
        :ok
    end
  end
end
