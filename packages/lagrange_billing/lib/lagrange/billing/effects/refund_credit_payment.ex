defmodule Lagrange.Billing.Effects.RefundCreditPayment do
  @moduledoc """
  Refunds a refunded grant's payment at the provider, with the run's key as
  the idempotency key (`billing/FR-025`).
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Resource.Effect

  @impl true
  def run(%{"payment_ref" => ref, "amount" => amount, "currency" => currency}, %{key: key}),
    do: Lagrange.Billing.Payments.refund(ref, %{amount: amount, currency: currency}, key)
end
