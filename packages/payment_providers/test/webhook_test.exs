# Stripe's webhook signature, its tolerance and a byte-changed body
defmodule PaymentProviders.WebhookTest do
  use ExUnit.Case, async: true

  alias PaymentProviders.Webhook

  # Oracle: `openssl dgst -sha256 -hmac whsec_test_secret` over "<t>.<payload>".
  @secret "whsec_test_secret"
  @payload ~s({"id":"evt_test_webhook","object":"event"})
  @at 1_492_774_577
  @v1 "88a022085c6bdb887b02cb26ff76dd681234d9675c0f22844059f55552a8883a"

  test "Stripe's signature over the raw body verifies" do
    header =
      "t=#{@at},v1=#{@v1},v0=6ffbb59b2300aae63f272406069a9788598b792a944a07aba816edb039989a39"

    assert {:ok, %{"id" => "evt_test_webhook"}} =
             Webhook.verify(@payload, header, @secret, now: @at + 10)

    assert Webhook.sign(@payload, @secret, @at) == "t=#{@at},v1=#{@v1}"
  end

  test "any one of several v1 signatures may match, as during a secret roll" do
    header = "t=#{@at},v1=#{String.duplicate("0", 64)},v1=#{@v1}"
    assert {:ok, _event} = Webhook.verify(@payload, header, @secret, now: @at)
  end

  @tag scenario: "billing/FR-011/S1"
  test "a signature older than five minutes is refused as a replay" do
    header = Webhook.sign(@payload, @secret, @at)
    assert {:ok, _event} = Webhook.verify(@payload, header, @secret, now: @at + 300)
    assert {:error, :too_old} = Webhook.verify(@payload, header, @secret, now: @at + 301)
  end

  @tag scenario: "billing/FR-011/S2"
  test "a signature 60 seconds ahead of the clock is accepted" do
    header = Webhook.sign(@payload, @secret, @at + 60)

    assert {:ok, %{"id" => "evt_test_webhook"}} =
             Webhook.verify(@payload, header, @secret, now: @at)
  end

  test "another secret, a missing header or no secret is refused" do
    header = Webhook.sign(@payload, @secret, @at)

    assert {:error, :bad_signature} =
             Webhook.verify(@payload, header, "whsec_other", now: @at)

    assert {:error, :no_signature} = Webhook.verify(@payload, nil, @secret, now: @at)
    assert {:error, :no_signature} = Webhook.verify(@payload, "t=#{@at}", @secret, now: @at)
    assert {:error, :no_signature} = Webhook.verify(@payload, "v1=#{@v1}", @secret, now: @at)
    assert {:error, :no_secret} = Webhook.verify(@payload, header, nil, now: @at)
  end

  test "changing any byte of a signed body fails verification" do
    header = Webhook.sign(@payload, @secret, @at)

    for index <- 0..(byte_size(@payload) - 1), delta <- [1, 128] do
      <<head::binary-size(^index), byte, rest::binary>> = @payload
      changed = <<head::binary, rem(byte + delta, 256), rest::binary>>

      assert {:error, :bad_signature} = Webhook.verify(changed, header, @secret, now: @at),
             "byte #{index} changed by #{delta} still verified"
    end
  end
end
