defmodule Axonn.Promoted.OneStripeTruth.OneSignatureRuleTest do
  @moduledoc """
  Promoted out of the archived change one-stripe-truth.

  A Stripe signature is verified one way, everywhere (`billing/FR-011`).

  The platform's billing webhook is graded through `Axonn.Billing.Webhook.deliver/3`
  against the wall clock, so its ages stay ten seconds clear of the 300 s
  boundary; an application's webhook is graded through
  `AxonnPayments.Webhook.verify/4` with an explicit `now`. Signatures are
  computed here from Stripe's published scheme, not by either verifier.
  """
  # Sync: fails when run async (2026-10-14 trial: passed alone three times; beside the other flipped modules the clock-skew property failed after one successful run).
  use Axonn.Platform.DataCase, async: false
  use ExUnitProperties

  require Ash.Query

  alias Axonn.Billing.ProviderEvent
  alias Axonn.Billing.Secret

  @moduletag scenario: "billing/FR-011"

  @secret "whsec_contract_secret"

  setup do
    previous = Application.get_env(:axonn, Axonn.Billing)

    Application.put_env(:axonn, Axonn.Billing,
      provider: Axonn.Billing.Providers.Stripe,
      secret_key: Secret.new("sk_test_contract"),
      webhook_secret: Secret.new(@secret)
    )

    on_exit(fn ->
      if previous,
        do: Application.put_env(:axonn, Axonn.Billing, previous),
        else: Application.delete_env(:axonn, Axonn.Billing)
    end)

    :ok
  end

  describe "a replayed event is refused in both places (billing/FR-011/S1)" do
    test "signed 301 seconds ago: the application's webhook refuses it" do
      {body, _ref} = event()
      now = 1_760_000_000

      assert {:error, _stale} =
               AxonnPayments.Webhook.verify(body, header(body, now - 301), @secret, now: now)

      assert {:ok, _event} =
               AxonnPayments.Webhook.verify(body, header(body, now - 300), @secret, now: now)
    end

    @tag subject: "Axonn.Billing/older-than-300-seconds-platform"
    property "older than 300 seconds: the platform refuses it and stores nothing" do
      check all(age <- StreamData.integer(310..100_000), max_runs: 25) do
        {body, ref} = event()
        signed_at = System.os_time(:second) - age

        assert {:error, :unverified} =
                 Axonn.Billing.Webhook.deliver("stripe", body, [
                   {"stripe-signature", header(body, signed_at)}
                 ])

        assert stored(ref) == []
      end
    end
  end

  describe "clock skew does not drop a real event (billing/FR-011/S2)" do
    @tag subject: "AxonnPayments.Webhook/60-seconds-ahead-both-accept"
    test "60 seconds ahead: both accept it" do
      {body, ref} = event()
      now = System.os_time(:second)
      signed = header(body, now + 60)

      assert {:ok, _event} = AxonnPayments.Webhook.verify(body, signed, @secret, now: now)

      assert {:ok, :accepted} =
               Axonn.Billing.Webhook.deliver("stripe", body, [{"stripe-signature", signed}])

      assert [_one] = stored(ref)
    end

    @tag subject: "Axonn.Billing.ProviderEvent/any-timestamp-ahead-of-receiver"
    property "any timestamp ahead of the receiver's clock is accepted by both" do
      check all(ahead <- StreamData.integer(1..86_400), max_runs: 25) do
        {body, ref} = event()
        now = System.os_time(:second)
        signed = header(body, now + ahead)

        assert {:ok, _event} = AxonnPayments.Webhook.verify(body, signed, @secret, now: now)

        assert {:ok, :accepted} =
                 Axonn.Billing.Webhook.deliver("stripe", body, [{"stripe-signature", signed}]),
               "#{ahead} s ahead was refused by the platform"

        assert [_one] = stored(ref)
      end
    end
  end

  defp event do
    ref = "evt_contract_" <> Integer.to_string(System.unique_integer([:positive]))

    body =
      Jason.encode!(%{
        "id" => ref,
        "type" => "invoice.paid",
        "created" => System.os_time(:second),
        "data" => %{"object" => %{"object" => "invoice", "customer" => "cus_contract"}}
      })

    {body, ref}
  end

  defp header(body, at) do
    v1 =
      :hmac
      |> :crypto.mac(:sha256, @secret, "#{at}.#{body}")
      |> Base.encode16(case: :lower)

    "t=#{at},v1=#{v1}"
  end

  defp stored(ref) do
    ProviderEvent
    |> Ash.Query.filter(event_ref == ^ref)
    |> Ash.read!(authorize?: false)
  end
end
