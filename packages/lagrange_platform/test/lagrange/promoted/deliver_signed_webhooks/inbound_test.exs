defmodule Lagrange.Promoted.DeliverSignedWebhooks.InboundTest do
  @moduledoc """
  `webhooks/FR-004/S1` -- an event delivered twice is processed once.
  `webhooks/FR-004/S2` -- an unverified event is refused.
  `webhooks/FR-004/S3` -- billing's provider is an inbound source.
  """
  use Lagrange.Platform.DataCase, async: true

  require Ash.Query

  alias Lagrange.Resource.Effects.Testing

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
      sources = Lagrange.Config.get_env(:lagrange_platform, Lagrange.Webhooks.Inbound)[:sources]
      send(sources["grader"][:test], {:handled, event})
      :ok
    end
  end

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_platform, %{
      Lagrange.Webhooks.Inbound => [
        sources: %{"grader" => [module: GraderSource, secret: @secret, test: self()]}
      ]
    })

    :ok
  end

  defp delivery(id, secret \\ @secret) do
    body = Jason.encode!(%{"id" => id, "type" => "thing.happened"})
    signature = :crypto.mac(:hmac, :sha256, secret, body) |> Base.encode16(case: :lower)
    {body, [{"x-grader-signature", signature}, {"content-type", "application/json"}]}
  end

  defp receipts(key) do
    Lagrange.Webhooks.InboundReceipt
    |> Ash.Query.filter(source == "grader" and key == ^key)
    |> Ash.read!(authorize?: false)
  end

  @tag subject: "webhooks/FR-004/the-same-verified-event-received-twice"
  test "the same verified event received twice is handled once" do
    {body, headers} = delivery("evt_twice")

    assert {:ok, :accepted} = Lagrange.Webhooks.Inbound.receive("grader", body, headers)
    assert {:ok, :duplicate} = Lagrange.Webhooks.Inbound.receive("grader", body, headers)
    assert [_one] = receipts("evt_twice")

    Testing.run_effects()
    Testing.run_effects()

    assert_received {:handled, %{ref: "evt_twice"}}
    refute_received {:handled, _event}
  end

  @tag subject: "webhooks/FR-004/a-wrongly-signed-event-is-refused"
  test "a wrongly signed event is refused and leaves nothing behind" do
    {body, headers} = delivery("evt_forged", "not-the-secret")

    assert {:error, :unverified} = Lagrange.Webhooks.Inbound.receive("grader", body, headers)
    assert receipts("evt_forged") == []

    Testing.run_effects()
    refute_received {:handled, _event}
  end
end
