defmodule Axonn.Billing.Workers.EndSubscriptions do
  @moduledoc """
  Asks the provider to cancel every subscription of an organization that is
  being offboarded and is not yet canceled (`tenancy/FR-014`).

  Writes nothing locally: the mirror moves when the provider's cancellation
  event is applied. The key is fixed per subscription, so a retry after a lost
  answer is the same cancellation at the provider. A provider error fails the
  attempt and Oban retries it; it never fails the offboarding.

  Unique on the tenant while waiting or running.
  """
  use Oban.Worker,
    queue: :billing_events,
    max_attempts: 20,
    unique: [
      keys: [:tenant_id],
      period: :infinity,
      states: [:available, :scheduled, :executing]
    ]

  alias Axonn.Billing

  @spec enqueue(Ash.UUID.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def enqueue(tenant_id), do: %{"tenant_id" => tenant_id} |> new() |> Oban.insert()

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"tenant_id" => tenant_id}}) do
    case Billing.provider() do
      nil -> :ok
      provider -> tenant_id |> unended() |> cancel_all(provider)
    end
  end

  defp unended(tenant_id), do: Billing.unended_subscriptions!(tenant_id, authorize?: false)

  defp cancel_all(subscriptions, provider) do
    Enum.reduce_while(subscriptions, :ok, fn subscription, :ok ->
      case provider.cancel(subscription.subscription_ref, "offboard-" <> subscription.id) do
        :ok -> {:cont, :ok}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
  end
end
