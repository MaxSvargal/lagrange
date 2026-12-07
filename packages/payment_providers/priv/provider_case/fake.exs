alias PaymentProviders.Providers.Fake

order = %{
  id: "order-1",
  attempt: 1,
  currency: "USD",
  total_cents: 1500,
  lines: [%{name: "Cup", unit_cents: 1500, quantity: 1}]
}

%{
  env: [fake: true],
  req_options: nil,
  order: order,
  prepare: fn fixtures ->
    Fake.reset()
    {:ok, %{ref: pending}} = Fake.start(order, "/back", "provider-case-pending")
    {:ok, %{ref: paid}} = Fake.start(order, "/back", "provider-case-paid")
    {:ok, %{ref: canceled}} = Fake.start(order, "/back", "provider-case-canceled")
    {:ok, _paid} = Fake.pay(paid)
    {:ok, _canceled} = Fake.cancel(canceled)

    Map.merge(fixtures, %{
      payments: [{pending, :pending}, {paid, :succeeded}, {canceled, :canceled}],
      forged: {Jason.encode!(%{"ref" => pending, "status" => "succeeded"}), [], {127, 0, 0, 1}},
      forged_ref: pending,
      refund: {paid, %{amount: 1500, currency: "USD"}}
    })
  end
}
