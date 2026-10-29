defmodule Lagrange.Promoted.DeliverSignedWebhooks.SignatureTest do
  @moduledoc """
  `webhooks/FR-001/S1` -- the published test vector signs and verifies.
  `webhooks/FR-001/S2` -- a tampered or stale delivery is refused.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Webhooks.Signature

  @secret "whsec_MfKQ9r8GKYqrTwjUPD8ILPZIo2LaLaSw"
  @id "msg_p5jXN8AQM9LWM0D4loKWxJek"
  @timestamp 1_614_265_330
  @body ~s({"test": 2432232314})
  @signature "v1,g0hM9SsE+OTPJTGt/tmIKtSyZlE3uFJELVlNIOLJ1OE="

  defp headers(signature, timestamp \\ @timestamp) do
    [
      {"webhook-id", @id},
      {"webhook-timestamp", Integer.to_string(timestamp)},
      {"webhook-signature", signature}
    ]
  end

  @tag subject: "webhooks/FR-001/the-standard-webhooks-vector-signs-to"
  test "the Standard Webhooks vector signs to its published signature and verifies" do
    assert Signature.sign(@secret, @id, @timestamp, @body) == @signature
    assert :ok = Signature.verify(@body, headers(@signature), @secret, now: @timestamp)

    assert :ok =
             Signature.verify(@body, headers("v1,bm90LXRoaXMtb25l " <> @signature), @secret,
               now: @timestamp
             )
  end

  @tag subject: "webhooks/FR-001/a-changed-body-and-a-stale"
  test "a changed body and a stale timestamp are refused, each named" do
    assert {:error, :signature_mismatch} =
             Signature.verify(~s({"test": 1}), headers(@signature), @secret, now: @timestamp)

    assert {:error, :timestamp_out_of_range} =
             Signature.verify(@body, headers(@signature), @secret, now: @timestamp + 600)
  end
end
