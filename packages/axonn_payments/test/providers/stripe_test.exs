# guards: design/FR-334, Stripe Checkout behind the provider interface
defmodule AxonnPayments.Providers.StripeTest do
  use ExUnit.Case, async: false

  alias AxonnPayments.Fake
  alias AxonnPayments.Providers.Stripe

  @order %{
    id: "order-7",
    attempt: 2,
    currency: "USD",
    total_cents: 3600,
    email: "buyer@example.com",
    lines: [%{name: "Mug", unit_cents: 1800, quantity: 2}]
  }

  setup do
    Fake.reset()
    Application.put_env(:axonn_payments, :secret_key, "sk_test_providers")
    Application.put_env(:axonn_payments, :webhook_secret, "whsec_test_providers")

    on_exit(fn ->
      Application.delete_env(:axonn_payments, :secret_key)
      Application.delete_env(:axonn_payments, :webhook_secret)
    end)

    :ok
  end

  test "a start opens one session per key and returns to the given page" do
    key = AxonnPayments.Provider.key(@order)

    assert {:ok, %{ref: "cs_" <> _ = ref, redirect: "https://checkout.stripe.com/" <> _}} =
             Stripe.start(@order, "https://shop.test/order-confirmation?order=order-7", key)

    assert {:ok, %{ref: ^ref}} = Stripe.start(@order, "https://shop.test/x", key)
    assert [session] = Fake.sessions()
    assert session["success_url"] == "https://shop.test/order-confirmation?order=order-7"
    assert session["client_reference_id"] == "order-7"
  end

  test "a session's payment is pending until paid, then succeeded for its total" do
    {:ok, %{ref: ref}} = Stripe.start(@order, "https://shop.test/r", "k")

    assert {:ok, %{status: :pending}} = Stripe.payment(ref)
    Fake.pay(ref)

    assert {:ok, %{status: :succeeded, amount: 3600, currency: "USD", order_id: "order-7"}} =
             Stripe.payment(ref)
  end

  test "a signed event names its session; a forged one is unverified" do
    {:ok, %{ref: ref}} = Stripe.start(@order, "https://shop.test/r", "k")
    {body, signature} = Fake.event(ref)
    {_body, forged} = Fake.event(ref, secret: "whsec_forged")

    assert Stripe.notification(body, [{"stripe-signature", signature}], {127, 0, 0, 1}) ==
             {:ok, ref}

    assert Stripe.notification(body, [{"stripe-signature", forged}], {127, 0, 0, 1}) ==
             {:error, :unverified}

    assert Stripe.notification(body, [], {127, 0, 0, 1}) == {:error, :unverified}

    {other, signed} = Fake.event(ref, type: "customer.created")
    assert Stripe.notification(other, [{"stripe-signature", signed}], {127, 0, 0, 1}) == :ignore
  end

  test "a refund is made once per key and read back as succeeded" do
    {:ok, %{ref: ref}} = Stripe.start(@order, "https://shop.test/r", "k")
    Fake.pay(ref)

    assert {:ok, refund} = Stripe.refund(ref, %{amount: 500, currency: "USD"}, "refund-order-7-0")

    assert {:ok, ^refund} =
             Stripe.refund(ref, %{amount: 500, currency: "USD"}, "refund-order-7-0")

    assert [%{"amount" => 500}] = Fake.refunds()
    assert Stripe.refund_status(refund) == {:ok, :succeeded}
  end

  test "an unpaid session has nothing to refund" do
    {:ok, %{ref: ref}} = Stripe.start(@order, "https://shop.test/r", "k")
    assert {:error, _reason} = Stripe.refund(ref, %{amount: 500, currency: "USD"}, "r")
    assert Fake.refunds() == []
  end

  test "without a key it is not configured" do
    Application.delete_env(:axonn_payments, :secret_key)
    refute Stripe.configured?()
    assert {:error, :not_set_up} = Stripe.start(@order, "https://shop.test/r", "k")
  end
end
