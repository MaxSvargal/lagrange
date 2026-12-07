defmodule OrderCore.RecurringTest do
  use ExUnit.Case, async: false

  alias OrderCore.Recurring
  alias OrderCore.Sources.Unlimited
  alias OrderCore.Store
  alias PaymentProviders.Providers.Fake

  @day 86_400
  @start ~U[2026-11-01 09:00:00Z]

  setup do
    Application.put_env(:payment_providers, :fake, true)
    Fake.reset()

    on_exit(fn ->
      Fake.reset()
      Application.delete_env(:payment_providers, :fake)
    end)

    store = Store.Memory.start()
    :ok = Unlimited.put(store, "pro", %{amount: 900, currency: "USD", title: "Pro"})

    request = %{source: Unlimited, ref: "pro", quantity: 1, kind: :plan, opts: [interval: :month]}
    {:ok, order} = OrderCore.place(store, [request], now: @start, buyer: "ann@example.com")
    {:ok, order} = OrderCore.start_payment(store, order.id)

    order_for_provider = %{id: order.id, total_cents: 900, currency: "USD"}

    {:ok, %{ref: ref}} =
      Fake.start(order_for_provider, "/back", "first-" <> order.id, save_method: true)

    {:ok, _paid} = Fake.pay(ref)
    {:ok, payment} = Fake.payment(ref)
    {:ok, order} = OrderCore.payment_fetched(store, order.id, Map.put(payment, :ref, ref))

    {:ok, subscription} =
      Recurring.subscribe(store, order, hd(order.lines), payment.method, now: @start)

    %{store: store, subscription: subscription}
  end

  defp at(days), do: DateTime.add(@start, days * @day)

  @tag scenario: "billing/FR-1966/S1"
  test "a failed renewal is past due for a day, then the retry on day 1 starts a new period",
       ctx do
    id = ctx.subscription.id
    assert ctx.subscription.period_end == at(30)
    assert Recurring.access(ctx.store, id, at(29)) == :active

    Fake.next_charges(:declined, 1)
    assert [%{status: :past_due}] = Recurring.renew_due(ctx.store, Fake, at(30))
    assert Recurring.access(ctx.store, id, at(30)) == :past_due
    assert Recurring.renew_due(ctx.store, Fake, DateTime.add(at(31), -1)) == []
    assert Recurring.access(ctx.store, id, DateTime.add(at(31), -1)) == :past_due

    assert [%{status: :active, period_end: period_end}] =
             Recurring.renew_due(ctx.store, Fake, at(31))

    assert period_end == ~U[2027-01-01 09:00:00Z]
    assert Recurring.access(ctx.store, id, at(31)) == :active
    assert length(Fake.charges()) == 2
  end

  @tag scenario: "billing/FR-1966/S2"
  test "cancelling on day 10 keeps access to day 30, charges no renewal and ends then", ctx do
    id = ctx.subscription.id
    assert {:ok, _subscription} = Recurring.cancel(ctx.store, id, at(10))

    assert Recurring.access(ctx.store, id, at(10)) == :active
    assert Recurring.access(ctx.store, id, DateTime.add(at(30), -1)) == :active

    assert [%{status: :ended}] = Recurring.renew_due(ctx.store, Fake, at(30))
    assert Recurring.access(ctx.store, id, at(30)) == :ended
    assert Fake.charges() == []
  end

  test "a renewal declined on day 0, day 1 and day 3 ends access", ctx do
    id = ctx.subscription.id
    Fake.next_charges(:declined, 3)

    assert [%{status: :past_due}] = Recurring.renew_due(ctx.store, Fake, at(30))
    assert [%{status: :past_due}] = Recurring.renew_due(ctx.store, Fake, at(31))
    assert Recurring.renew_due(ctx.store, Fake, at(32)) == []
    assert [%{status: :ended}] = Recurring.renew_due(ctx.store, Fake, at(33))
    assert Recurring.access(ctx.store, id, at(33)) == :ended
  end
end
