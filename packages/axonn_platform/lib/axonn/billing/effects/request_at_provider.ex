defmodule Axonn.Billing.Effects.RequestAtProvider do
  @moduledoc """
  Sends a recorded plan change, cancellation or credit to the billing
  provider, with the run's key as the idempotency key (`platform/FR-021`).
  """
  @behaviour Axonn.Resource.Effect

  @impl true
  def run(payload, %{key: key}) do
    case Axonn.Billing.provider() do
      nil -> {:error, "billing is not configured"}
      provider -> call(provider, payload, key)
    end
  end

  defp call(provider, %{"call" => "change_plan", "ref" => ref, "refs" => refs}, key),
    do: provider.change_plan(ref, refs, key)

  defp call(provider, %{"call" => "cancel", "ref" => ref}, key), do: provider.cancel(ref, key)

  defp call(provider, %{"call" => "credit", "ref" => ref, "amount" => amount}, key),
    do: provider.credit(ref, amount, key)
end
