defmodule Axonn.Billing.Providers.StripeTest do
  @moduledoc """
  The Stripe client's requests, against `Req.Test` stubs (no network), and its
  webhook verification against the published `Stripe-Signature` scheme
  (`billing/FR-002/S3`).
  """
  # Sync: binds the node-global billing provider config.
  use ExUnit.Case, async: false

  alias Axonn.Billing.Providers.Stripe
  alias Axonn.Billing.Secret

  @secret "whsec_test_secret"

  setup do
    previous = Application.get_env(:axonn, Axonn.Billing)

    Application.put_env(:axonn, Axonn.Billing,
      provider: Stripe,
      secret_key: Secret.new("sk_test_123"),
      webhook_secret: Secret.new(@secret),
      meter_event_name: "axonn_tokens",
      req_options: [plug: {Req.Test, Stripe}]
    )

    on_exit(fn ->
      if previous,
        do: Application.put_env(:axonn, Axonn.Billing, previous),
        else: Application.delete_env(:axonn, Axonn.Billing)
    end)

    test_pid = self()

    Req.Test.stub(Stripe, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)

      send(
        test_pid,
        {:request, conn.method, conn.request_path, URI.decode_query(body), conn.req_headers}
      )

      Req.Test.json(conn, response(conn.method, conn.request_path))
    end)

    :ok
  end

  defp response("GET", "/v1/subscriptions/sub_metered_first"),
    do: %{
      "items" => %{
        "data" => [
          %{"id" => "si_meter", "price" => %{"recurring" => %{"usage_type" => "metered"}}},
          %{"id" => "si_plan", "price" => %{"recurring" => %{"usage_type" => "licensed"}}}
        ]
      }
    }

  defp response("GET", "/v1/subscriptions/sub_state"),
    do: %{
      "object" => "subscription",
      "id" => "sub_state",
      "status" => "active",
      "current_period_start" => 1_760_000_000,
      "current_period_end" => 1_762_592_000,
      "items" => %{
        "data" => [
          %{
            "id" => "si_meter",
            "price" => %{"id" => "price_meter", "recurring" => %{"usage_type" => "metered"}}
          },
          %{
            "id" => "si_plan",
            "price" => %{"id" => "price_team", "recurring" => %{"usage_type" => "licensed"}}
          }
        ]
      }
    }

  defp response("GET", "/v1/subscriptions/" <> _),
    do: %{"items" => %{"data" => [%{"id" => "si_1"}]}}

  defp response(_, "/v1/customers"), do: %{"id" => "cus_1"}
  defp response("GET", "/v1/checkout/sessions"), do: %{"object" => "list", "data" => []}
  defp response(_, "/v1/checkout/sessions"), do: %{"url" => "https://checkout.stripe.test/s"}
  defp response(_, "/v1/billing_portal/sessions"), do: %{"url" => "https://portal.stripe.test/p"}
  defp response(_, _), do: %{"ok" => true}

  defp header(headers, name), do: headers |> List.keyfind(name, 0) |> elem(1)

  defp assert_write(method, path) do
    assert_receive {:request, ^method, ^path, form, headers}
    assert header(headers, "stripe-version") == Stripe.Request.version()
    assert header(headers, "authorization") == "Bearer sk_test_123"
    {form, headers}
  end

  describe "calls" do
    @tag subject: "Axonn.Billing.Providers.Stripe/creates-customer-named-tenant-idempotent"
    test "creates a customer named for the tenant, idempotent per tenant" do
      assert {:ok, "cus_1"} = Stripe.create_customer(%{id: "t1", name: "Acme"})
      {form, headers} = assert_write("POST", "/v1/customers")
      assert form == %{"name" => "Acme", "metadata[tenant_id]" => "t1"}
      assert header(headers, "idempotency-key") == "customer-t1"
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/checks-out-plan-s-price"
    test "checks out the plan's price and its metered price" do
      refs = %{"price" => "price_team", "meter_price" => "price_meter"}

      assert {:ok, "https://checkout.stripe.test/s"} =
               Stripe.checkout_url("cus_1", refs, "https://r", "https://c")

      {form, headers} = assert_write("POST", "/v1/checkout/sessions")

      assert form["mode"] == "subscription"
      assert form["customer"] == "cus_1"
      assert form["line_items[0][price]"] == "price_team"
      assert form["line_items[0][quantity]"] == "1"
      assert form["line_items[1][price]"] == "price_meter"
      assert form["success_url"] == "https://r"
      assert form["cancel_url"] == "https://c"
      assert form["metadata[price]"] == "price_team"
      assert is_binary(header(headers, "idempotency-key"))
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/opens-portal"
    test "opens the portal" do
      assert {:ok, "https://portal.stripe.test/p"} = Stripe.portal_url("cus_1", "https://r")
      {form, _} = assert_write("POST", "/v1/billing_portal/sessions")
      assert form == %{"customer" => "cus_1", "return_url" => "https://r"}
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/changes-plan-subscription-s-item"
    test "changes the plan on the subscription's item, with the caller's key" do
      assert :ok = Stripe.change_plan("sub_1", %{"price" => "price_scale"}, "key-1")
      assert_write("GET", "/v1/subscriptions/sub_1")
      {form, headers} = assert_write("POST", "/v1/subscriptions/sub_1")
      assert form == %{"items[0][id]" => "si_1", "items[0][price]" => "price_scale"}
      assert header(headers, "idempotency-key") == "key-1"
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/moves-plan-item-metered-item"
    test "moves the plan item and the metered item beside it, whichever Stripe lists first" do
      assert :ok =
               Stripe.change_plan(
                 "sub_metered_first",
                 %{"price" => "price_scale", "meter_price" => "price_meter_scale"},
                 "key-5"
               )

      assert_write("GET", "/v1/subscriptions/sub_metered_first")
      {form, _headers} = assert_write("POST", "/v1/subscriptions/sub_metered_first")

      assert form == %{
               "items[0][id]" => "si_plan",
               "items[0][price]" => "price_scale",
               "items[1][id]" => "si_meter",
               "items[1][price]" => "price_meter_scale"
             }
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/reads-subscription-s-current-state"
    test "reads a subscription's current state in the shape an event carries" do
      assert {:ok, state} = Stripe.fetch_subscription("sub_state")
      assert_write("GET", "/v1/subscriptions/sub_state")

      assert state == %{
               ref: "sub_state",
               status: "active",
               price: "price_team",
               current_period_start: DateTime.from_unix!(1_760_000_000),
               current_period_end: DateTime.from_unix!(1_762_592_000)
             }
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/subscription-stripe-does-not-know"
    test "a subscription Stripe does not know is an error, not an empty answer" do
      Req.Test.stub(Stripe, fn conn ->
        conn
        |> Plug.Conn.put_status(404)
        |> Req.Test.json(%{"error" => %{"message" => "No such subscription"}})
      end)

      assert {:error, {:stripe, 404, "No such subscription"}} =
               Stripe.fetch_subscription("sub_gone")
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/cancels"
    test "cancels" do
      assert :ok = Stripe.cancel("sub_1", "key-2")
      {_, headers} = assert_write("DELETE", "/v1/subscriptions/sub_1")
      assert header(headers, "idempotency-key") == "key-2"
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/credits-customer-s-balance"
    test "credits the customer's balance" do
      assert :ok = Stripe.credit("cus_1", 500, "key-3")
      {form, _} = assert_write("POST", "/v1/customers/cus_1/balance_transactions")
      assert form == %{"amount" => "-500", "currency" => "usd"}
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/reports-overage-meter-event-identified"
    test "reports overage as a meter event identified by the report's key" do
      assert :ok = Stripe.report_usage("cus_1", 300, "key-4")
      {form, headers} = assert_write("POST", "/v1/billing/meter_events")

      assert form == %{
               "event_name" => "axonn_tokens",
               "payload[stripe_customer_id]" => "cus_1",
               "payload[value]" => "300",
               "identifier" => "key-4"
             }

      assert header(headers, "idempotency-key") == "key-4"
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/stripe-error-error-stripe-s"
    test "a Stripe error is an error, with Stripe's message" do
      Req.Test.stub(Stripe, fn conn ->
        conn
        |> Plug.Conn.put_status(402)
        |> Req.Test.json(%{"error" => %{"message" => "card declined"}})
      end)

      assert {:error, {:stripe, 402, "card declined"}} = Stripe.cancel("sub_1", "k")
    end
  end

  describe "webhook verification" do
    @now 1_760_000_000

    defp event_body do
      Jason.encode!(%{
        "id" => "evt_1",
        "type" => "customer.subscription.updated",
        "created" => @now,
        "data" => %{
          "object" => %{
            "object" => "subscription",
            "id" => "sub_1",
            "customer" => "cus_1",
            "status" => "unpaid",
            "items" => %{
              "data" => [
                %{
                  "price" => %{"id" => "price_meter", "recurring" => %{"usage_type" => "metered"}}
                },
                %{
                  "price" => %{"id" => "price_team", "recurring" => %{"usage_type" => "licensed"}},
                  "current_period_start" => @now - 10,
                  "current_period_end" => @now + 10
                }
              ]
            }
          }
        }
      })
    end

    defp headers(signature), do: [{"stripe-signature", signature}]

    defp signed(body, secret \\ @secret, at \\ @now),
      do: "t=#{at},v1=#{digest(secret, at, body)}"

    defp digest(secret, at, body),
      do: :crypto.mac(:hmac, :sha256, secret, "#{at}.#{body}") |> Base.encode16(case: :lower)

    @tag subject: "Axonn.Billing.Providers.Stripe/valid-signature-yields-event-mapped"
    test "a valid signature yields the event, mapped onto billing's terms" do
      body = event_body()
      assert {:ok, [event]} = Stripe.verify_webhook(body, headers(signed(body)), @now)

      assert event.ref == "evt_1"
      assert event.customer_ref == "cus_1"
      assert event.subscription.status == "past_due"
      assert event.subscription.price == "price_team"
      assert event.subscription.current_period_start == DateTime.from_unix!(@now - 10)
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/any-one-several-v1-signatures"
    test "any one of several v1 signatures verifies, as during a secret roll" do
      body = event_body()
      header = "t=#{@now},v1=#{String.duplicate("0", 64)},v1=#{digest(@secret, @now, body)}"
      assert {:ok, [_]} = Stripe.verify_webhook(body, headers(header), @now)
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/tampered-body-refused"
    test "a tampered body is refused" do
      body = event_body()

      assert {:error, :unverified} =
               Stripe.verify_webhook(body <> " ", headers(signed(body)), @now)
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/wrong-secret-refused"
    test "a wrong secret is refused" do
      body = event_body()

      assert {:error, :unverified} =
               Stripe.verify_webhook(body, headers(signed(body, "whsec_other")), @now)
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/older-than-five-minutes-refused"
    test "older than five minutes is refused; ahead of the clock is accepted" do
      body = event_body()

      assert {:ok, [_]} =
               Stripe.verify_webhook(body, headers(signed(body, @secret, @now - 300)), @now)

      assert {:error, :unverified} =
               Stripe.verify_webhook(body, headers(signed(body, @secret, @now - 301)), @now)

      assert {:ok, [_]} =
               Stripe.verify_webhook(body, headers(signed(body, @secret, @now + 301)), @now)
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/platform-verifies-what-application-s"
    test "the platform verifies what an application's webhook verifies" do
      body = event_body()
      header = AxonnPayments.Webhook.sign(body, @secret, @now)

      assert {:ok, _event} = AxonnPayments.Webhook.verify(body, header, @secret, now: @now)
      assert {:ok, [_]} = Stripe.verify_webhook(body, headers(header), @now)
    end

    @tag subject: "Axonn.Billing.Providers.Stripe/missing-malformed-header-refused"
    test "a missing or malformed header is refused" do
      body = event_body()
      assert {:error, :unverified} = Stripe.verify_webhook(body, [], @now)
      assert {:error, :unverified} = Stripe.verify_webhook(body, headers("v1=abc"), @now)
    end
  end
end
