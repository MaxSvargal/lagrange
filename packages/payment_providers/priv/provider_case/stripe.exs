session = fn id, status, payment_status ->
  %{
    "id" => id,
    "status" => status,
    "payment_status" => payment_status,
    "amount_total" => 1500,
    "currency" => "usd",
    "client_reference_id" => "order-1",
    "payment_intent" => "pi_" <> id
  }
end

intent = fn id, status ->
  %{"id" => id, "status" => status, "amount" => 1500, "currency" => "usd"}
end

%{
  env: [secret_key: "sk_test_provider_case", webhook_secret: "whsec_provider_case"],
  req_options: :req_options,
  answers: [
    {"POST", ~r{^/v1/checkout/sessions$}, nil,
     {200, %{"id" => "cs_test_new", "url" => "https://checkout.stripe.com/c/pay/cs_test_new"}}},
    {"GET", ~r{^/v1/checkout/sessions/}, "cs_open", {200, session.("cs_open", "open", "unpaid")}},
    {"GET", ~r{^/v1/checkout/sessions/}, "cs_paid", {200, session.("cs_paid", "complete", "paid")}},
    {"GET", ~r{^/v1/checkout/sessions/}, "cs_expired",
     {200, session.("cs_expired", "expired", "unpaid")}},
    {"GET", ~r{^/v1/payment_intents/}, "pi_processing", {200, intent.("pi_processing", "processing")}},
    {"GET", ~r{^/v1/payment_intents/}, "pi_done", {200, intent.("pi_done", "succeeded")}},
    {"GET", ~r{^/v1/payment_intents/}, "pi_failed",
     {200, intent.("pi_failed", "requires_payment_method")}},
    {"POST", ~r{^/v1/refunds$}, nil, {200, %{"id" => "re_provider_case", "status" => "succeeded"}}}
  ],
  order: %{
    id: "order-1",
    attempt: 1,
    currency: "USD",
    total_cents: 1500,
    lines: [%{name: "Cup", unit_cents: 1500, quantity: 1}]
  },
  payments: [
    {"cs_open", :pending},
    {"cs_paid", :succeeded},
    {"cs_expired", :canceled},
    {"pi_processing", :pending},
    {"pi_done", :succeeded},
    {"pi_failed", :canceled}
  ],
  forged: {
    Jason.encode!(%{
      "type" => "checkout.session.completed",
      "data" => %{"object" => %{"id" => "cs_open", "payment_status" => "paid"}}
    }),
    [{"stripe-signature", "t=1700000000,v1=00"}],
    {54, 187, 174, 169}
  },
  forged_ref: "cs_open",
  refund: {"cs_paid", %{amount: 1500, currency: "USD"}},
  refund_request: ~r{^/v1/refunds$}
}
