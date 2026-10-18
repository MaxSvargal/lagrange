defmodule Axonn.Promoted.DeliverSignedWebhooks.InboundTest do
  @moduledoc """
  `webhooks/FR-004/S1` -- an event delivered twice is processed once.
  `webhooks/FR-004/S2` -- an unverified event is refused.
  `webhooks/FR-004/S3` -- billing's provider is an inbound source.
  """
  # Sync: swaps the node-wide inbound sources and registers one process name.
  use Axonn.Platform.DataCase, async: false

  require Ash.Query

  alias Axonn.Resource.Effects.Testing

  @secret "grader-inbound-secret"

  defmodule GraderSource do
    def key, do: "grader"

    def verify(raw_body, headers, secret) do
      expected = :crypto.mac(:hmac, :sha256, secret, raw_body) |> Base.encode16(case: :lower)

      case List.keyfind(headers, "x-grader-signature", 0) do
        {_, ^expected} -> :ok
        _other -> {:error, :signature_mismatch}
      end
    end

    def normalize(payload), do: %{ref: payload["id"], kind: payload["type"]}
    def idempotency_key(payload), do: payload["id"]

    def handle(event) do
      send(:webhooks_inbound_grader, {:handled, event})
      :ok
    end
  end

  setup do
    previous = Application.get_env(:axonn, Axonn.Webhooks.Inbound)

    Application.put_env(:axonn, Axonn.Webhooks.Inbound,
      sources: %{"grader" => [module: GraderSource, secret: @secret]}
    )

    Process.register(self(), :webhooks_inbound_grader)

    on_exit(fn ->
      if previous,
        do: Application.put_env(:axonn, Axonn.Webhooks.Inbound, previous),
        else: Application.delete_env(:axonn, Axonn.Webhooks.Inbound)
    end)

    :ok
  end

  defp delivery(id, secret \\ @secret) do
    body = Jason.encode!(%{"id" => id, "type" => "thing.happened"})
    signature = :crypto.mac(:hmac, :sha256, secret, body) |> Base.encode16(case: :lower)
    {body, [{"x-grader-signature", signature}, {"content-type", "application/json"}]}
  end

  defp receipts(key) do
    Axonn.Webhooks.InboundReceipt
    |> Ash.Query.filter(source == "grader" and key == ^key)
    |> Ash.read!(authorize?: false)
  end

  @tag subject: "webhooks/FR-004/the-same-verified-event-received-twice"
  test "the same verified event received twice is handled once" do
    {body, headers} = delivery("evt_twice")

    assert {:ok, :accepted} = Axonn.Webhooks.Inbound.receive("grader", body, headers)
    assert {:ok, :duplicate} = Axonn.Webhooks.Inbound.receive("grader", body, headers)
    assert [_one] = receipts("evt_twice")

    Testing.run_effects()
    Testing.run_effects()

    assert_received {:handled, %{ref: "evt_twice"}}
    refute_received {:handled, _event}
  end

  @tag subject: "webhooks/FR-004/a-wrongly-signed-event-is-refused"
  test "a wrongly signed event is refused and leaves nothing behind" do
    {body, headers} = delivery("evt_forged", "not-the-secret")

    assert {:error, :unverified} = Axonn.Webhooks.Inbound.receive("grader", body, headers)
    assert receipts("evt_forged") == []

    Testing.run_effects()
    refute_received {:handled, _event}
  end

  @tag subject: "webhooks/FR-004/billing-s-stripe-provider-is-the"
  test "billing's Stripe provider is the stripe inbound source" do
    stripe = Axonn.Billing.Providers.Stripe

    behaviours =
      stripe.module_info(:attributes) |> Keyword.get_values(:behaviour) |> List.flatten()

    assert Axonn.Webhooks.Inbound in behaviours
    assert stripe.key() == "stripe"
    assert stripe.idempotency_key(%{"id" => "evt_1Q2w3E"}) == "evt_1Q2w3E"
  end
end
