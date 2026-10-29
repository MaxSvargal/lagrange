defmodule Lagrange.Billing.Workers.EndSubscriptions do
  @moduledoc """
  Ends every subscription of an organization that is being offboarded and
  is not yet canceled (`tenancy/FR-014`). Each is canceled at its period
  end, so it is never charged for another period. An error fails the
  attempt and Oban retries it; it never fails the offboarding.

  Unique on the tenant while waiting or running.
  """
  @moduledoc tier: :internal
  use Oban.Worker,
    queue: :billing_events,
    max_attempts: 20,
    unique: [
      keys: [:tenant_id],
      period: :infinity,
      states: [:available, :scheduled, :executing]
    ]

  alias Lagrange.Billing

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
    if Billing.owned?(subscription) do
      with {:ok, _canceled} <- Billing.cancel(subscription), do: :ok
    else
      :ok
    end
  end
end
