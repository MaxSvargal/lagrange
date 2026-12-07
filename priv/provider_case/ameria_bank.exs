opaque = Jason.encode!(%{v: 1, o: "order-1", a: 150_000, c: "AMD"})

details = fn status, refunded ->
  %{
    "OrderStatus" => status,
    "Amount" => 10,
    "Currency" => "051",
    "RefundedAmount" => refunded,
    "Opaque" => opaque,
    "ResponseCode" => "00"
  }
end

%{
  env: [
    ameriabank: [client_id: "provider-case", username: "user", password: "secret", mode: "test"],
    order_numbers: PaymentProviders.ProviderCase.Numbers
  ],
  req_options: :ameriabank_req_options,
  answers: [
    {"POST", ~r{/InitPayment$}, nil, {200, %{"PaymentID" => "pc-new", "ResponseCode" => 1}}},
    {"POST", ~r{/GetPaymentDetails$}, "pc-new",
     {200, %{"OrderStatus" => "0", "Opaque" => "", "ResponseCode" => "00"}}},
    {"POST", ~r{/GetPaymentDetails$}, "pc-pending", {200, details.("0", 0)}},
    {"POST", ~r{/GetPaymentDetails$}, "pc-preauthorized", {200, details.("1", 0)}},
    {"POST", ~r{/GetPaymentDetails$}, "pc-paid", {200, details.("2", 0)}},
    {"POST", ~r{/GetPaymentDetails$}, "pc-declined", {200, details.("6", 0)}},
    {"POST", ~r{/GetPaymentDetails$}, "pc-refunded", [{200, details.("2", 0)}, {200, details.("2", 10)}]},
    {"POST", ~r{/RefundPayment$}, nil, {200, %{"ResponseCode" => "00"}}}
  ],
  order: %{
    id: "order-1",
    attempt: 1,
    currency: "AMD",
    total_cents: 150_000,
    lines: [%{name: "Cup", unit_cents: 150_000, quantity: 1}]
  },
  payments: [
    {"t.pc-pending", :pending},
    {"t.pc-preauthorized", :waiting_for_capture},
    {"t.pc-paid", :succeeded},
    {"t.pc-declined", :canceled}
  ],
  forged: {
    Jason.encode!(%{"PaymentID" => "pc-pending", "OrderStatus" => "2"}),
    [],
    {127, 0, 0, 1}
  },
  forged_ref: "t.pc-pending",
  refund: {"t.pc-refunded", %{amount: 150_000, currency: "AMD"}},
  refund_request: ~r{/RefundPayment$}
}
