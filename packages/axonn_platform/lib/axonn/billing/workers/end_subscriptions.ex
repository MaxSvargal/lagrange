defmodule Axonn.Billing.Workers.EndSubscriptions do
  @moduledoc """
  Ends every subscription of an organization that is being offboarded and
  is not yet canceled (`tenancy/FR-014`). One the platform owns is canceled
  at its period end, so it is never charged for another period; one a
  provider still owns is canceled there, and its mirror moves when the
  provider's event is applied.

  The provider's key is fixed per subscription, so a retry after a lost
  answer is the same cancellation. An error fails the attempt and Oban
  retries it; it never fails the offboarding.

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
    tenant_id
    |> unended()
    |> Enum.reduce_while(:ok, fn subscription, :ok ->
      case end_subscription(subscription) do
        :ok -> {:cont, :ok}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
  end

  defp unended(tenant_id), do: Billing.unended_subscriptions!(tenant_id, authorize?: false)

  defp end_subscription(subscription) do
    cond do
      Billing.owned?(subscription) ->
        with {:ok, _canceled} <- Billing.cancel(subscription), do: :ok

      provider = Billing.provider() ->
        provider.cancel(subscription.subscription_ref, "offboard-" <> subscription.id)

      true ->
        :ok
    end
  end
end
