defmodule Lagrange.Billing.Effects.RefundCreditPayment do
  @moduledoc """
  Refunds a refunded grant's payment at the provider that took it, with the
  run's key as the idempotency key (`billing/FR-025`). A run queued with no
  `"provider"` refunds at the release's provider.
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Resource.Effect

  alias Lagrange.Billing.Payments

  @impl true
  def run(%{"payment_ref" => ref, "amount" => amount, "currency" => currency} = payload, %{
        key: key
      }),
      do: Payments.refund(ref, %{amount: amount, currency: currency}, key, at(payload))

  defp at(%{"provider" => id}) when is_binary(id), do: [provider: Payments.offered_provider(id)]
  defp at(_payload), do: []
end
