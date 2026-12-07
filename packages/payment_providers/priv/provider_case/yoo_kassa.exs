payment = fn id, status ->
  %{
    "id" => id,
    "status" => status,
    "amount" => %{"value" => "15.00", "currency" => "RUB"},
    "metadata" => %{"order_id" => "order-1"}
  }
end

%{
  env: [yookassa: [shop_id: "100500", secret_key: "test_provider_case"]],
  req_options: :yookassa_req_options,
  answers: [
    {"POST", ~r{^/v3/payments$}, nil,
     {200,
      %{
        "id" => "pc-new",
        "status" => "pending",
        "confirmation" => %{"confirmation_url" => "https://yoomoney.ru/checkout/payments/v2/contract?orderId=pc-new"}
      }}},
    {"GET", ~r{^/v3/payments/}, "pc-pending", {200, payment.("pc-pending", "pending")}},
    {"GET", ~r{^/v3/payments/}, "pc-capture",
     {200, payment.("pc-capture", "waiting_for_capture")}},
    {"GET", ~r{^/v3/payments/}, "pc-paid", {200, payment.("pc-paid", "succeeded")}},
    {"GET", ~r{^/v3/payments/}, "pc-canceled", {200, payment.("pc-canceled", "canceled")}},
    {"POST", ~r{^/v3/refunds$}, nil, {200, %{"id" => "pc-refund", "status" => "succeeded"}}}
  ],
  order: %{
    id: "order-1",
    attempt: 1,
    currency: "RUB",
    total_cents: 1500,
    lines: [%{name: "Cup", unit_cents: 1500, quantity: 1}]
  },
  payments: [
    {"pc-pending", :pending},
    {"pc-capture", :waiting_for_capture},
    {"pc-paid", :succeeded},
    {"pc-canceled", :canceled}
  ],
  forged: {
    Jason.encode!(%{
      "type" => "notification",
      "event" => "payment.succeeded",
      "object" => %{"id" => "pc-pending", "status" => "succeeded"}
    }),
    [],
    {185, 71, 76, 1}
  },
  forged_ref: "pc-pending",
  refund: {"pc-paid", %{amount: 1500, currency: "RUB"}},
  refund_request: ~r{^/v3/refunds$}
}
