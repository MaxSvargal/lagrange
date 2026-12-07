# Stripe Checkout behind the provider interface
defmodule PaymentProviders.Providers.StripeTest do
  # Sync: node_global, app_env -- PaymentProviders.Fake and the provider keys are shared by the whole run.
  use ExUnit.Case, async: false

  alias PaymentProviders.Fake
  alias PaymentProviders.Providers.Stripe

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
    Application.put_env(:payment_providers, :req_options, plug: PaymentProviders.Fake)
    Application.put_env(:payment_providers, :secret_key, "sk_test_providers")
    Application.put_env(:payment_providers, :webhook_secret, "whsec_test_providers")

    on_exit(fn ->
      Application.delete_env(:payment_providers, :secret_key)
      Application.delete_env(:payment_providers, :webhook_secret)
    end)

    :ok
  end

  test "a start opens one session per key and returns to the given page" do
    key = PaymentProviders.Provider.key(@order)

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

  describe "recurring" do
    setup do
      {:ok, %{ref: ref}} = Stripe.start(@order, "https://shop.test/r", "first", save_method: true)
      assert [%{"customer_creation" => "always"}] = Fake.sessions()
      Fake.pay(ref)
      %{ref: ref}
    end

    test "a first payment saves the customer's card", %{ref: ref} do
      assert {:ok, %{status: :succeeded, method: "cus_" <> _ = method}} = Stripe.payment(ref)
      assert [_customer, "pm_" <> _] = String.split(method, "/")
    end

    test "a saved card is charged off-session once per key", %{ref: ref} do
      {:ok, %{method: method}} = Stripe.payment(ref)
      charge = %{amount: 900, currency: "USD", description: "Pro", reference: "charge-1"}

      assert {:ok, "pi_" <> _ = intent} = Stripe.charge(method, charge, "sub-1-1")
      assert {:ok, ^intent} = Stripe.charge(method, charge, "sub-1-1")

      assert {:ok, %{status: :succeeded, amount: 900, currency: "USD", order_id: "charge-1"}} =
               Stripe.payment(intent)

      assert length(Fake.intents()) == 2
    end

    test "an off-session charge is refunded at its payment intent", %{ref: ref} do
      {:ok, %{method: method}} = Stripe.payment(ref)
      charge = %{amount: 900, currency: "USD", description: "Pro"}
      {:ok, intent} = Stripe.charge(method, charge, "sub-1-2")

      assert {:ok, "re_" <> _} = Stripe.refund(intent, %{amount: 400, currency: "USD"}, "r-pi")
      assert [%{"payment_intent" => ^intent, "amount" => 400}] = Fake.refunds()
    end

    test "a refused card is declined and one the bank holds needs the customer", %{ref: ref} do
      {:ok, %{method: method}} = Stripe.payment(ref)
      charge = %{amount: 900, currency: "USD", description: "Pro"}

      Fake.decline_next("card_declined")
      assert Stripe.charge(method, charge, "a") == {:declined, "card_declined"}
      assert Stripe.charge(method, charge, "a") == {:declined, "card_declined"}

      Fake.decline_next("authentication_required")
      assert {:requires_action, "pi_" <> _, nil} = Stripe.charge(method, charge, "b")
    end

    test "an unknown card is never charged" do
      charge = %{amount: 900, currency: "USD", description: "Pro"}
      assert {:declined, _reason} = Stripe.charge("pm_alone", charge, "c")
      assert {:declined, "resource_missing"} = Stripe.charge("cus_x/pm_x", charge, "d")
      assert [%{"setup_future_usage" => "off_session"}] = Fake.intents()
    end
  end

  test "a charge the bank holds sends the customer to the page Stripe offers for it" do
    url = "https://hooks.stripe.com/3d_secure_2/hosted?pi=pi_held"

    intent = %{
      "id" => "pi_held",
      "status" => "requires_action",
      "next_action" => %{"type" => "redirect_to_url", "redirect_to_url" => %{"url" => url}}
    }

    charge = %{amount: 900, currency: "USD", description: "Pro"}

    for {status, body} <- [
          {200, intent},
          {402, %{"error" => %{"code" => "authentication_required", "payment_intent" => intent}}}
        ] do
      plug = fn conn -> conn |> Plug.Conn.put_status(status) |> Req.Test.json(body) end
      Application.put_env(:payment_providers, :req_options, plug: plug)

      assert Stripe.charge("cus_x/pm_x", charge, "held-#{status}") ==
               {:requires_action, "pi_held", url}
    end
  end

  test "ISK and UGX go to Stripe as hundredths and come back as whole units" do
    order = %{
      @order
      | currency: "ISK",
        total_cents: 3600,
        lines: [%{name: "Mug", unit_cents: 1800, quantity: 2}]
    }

    {:ok, %{ref: ref}} = Stripe.start(order, "https://shop.test/r", "isk", save_method: true)

    assert [%{"amount_total" => 360_000}] = Fake.sessions()
    Fake.pay(ref)

    assert {:ok, %{status: :succeeded, amount: 3600, currency: "ISK", method: method}} =
             Stripe.payment(ref)

    assert {:ok, _refund} = Stripe.refund(ref, %{amount: 500, currency: "ISK"}, "refund-isk-0")
    assert [%{"amount" => 50_000}] = Fake.refunds()

    assert {:ok, intent} =
             Stripe.charge(method, %{amount: 900, currency: "UGX", description: "Pro"}, "ugx-1")

    assert %{"amount" => 90_000} = List.last(Fake.intents())
    assert {:ok, %{amount: 900, currency: "UGX"}} = Stripe.payment(intent)

    assert PaymentProviders.Stripe.from_stripe(90_050, "ugx") == nil
    assert PaymentProviders.Stripe.from_stripe(90_050, "usd") == 90_050
  end

  test "a payment without saving keeps no card" do
    {:ok, %{ref: ref}} = Stripe.start(@order, "https://shop.test/r", "k")
    Fake.pay(ref)
    assert {:ok, payment} = Stripe.payment(ref)
    refute Map.has_key?(payment, :method)
  end

  test "without a key it is not configured" do
    Application.delete_env(:payment_providers, :secret_key)
    refute Stripe.configured?()
    assert {:error, :not_set_up} = Stripe.start(@order, "https://shop.test/r", "k")
  end

  @tag scenario: "billing/FR-012/S1"
  test "a pasted publishable key is kept, named, and calls no Stripe API" do
    PaymentProviders.TestConfig.with_config(:payment_providers, secret_key: "pk_live_pasted")

    assert PaymentProviders.Config.get_env(:secret_key) == "pk_live_pasted"
    assert PaymentProviders.Stripe.mode() == :not_set_up
    refute Stripe.configured?()
    assert {:error, :not_set_up} = Stripe.start(@order, "https://shop.test/r", "k")
    assert Fake.sessions() == []
    assert PaymentProviders.Key.looks_like("pk_live_pasted") == :publishable_key
  end
end
