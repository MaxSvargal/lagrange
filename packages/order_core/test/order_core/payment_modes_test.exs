defmodule OrderCore.PaymentModesTest do
  use ExUnit.Case, async: true

  alias OrderCore.Sources.{Stock, Unlimited}
  alias OrderCore.Store

  @now ~U[2026-12-07 12:00:00Z]

  setup do
    store = Store.Memory.start()
    :ok = Unlimited.put(store, "room", %{amount: 3000, currency: "USD", title: "Room"})
    :ok = Stock.put(store, "candle", %{amount: 900, currency: "USD", title: "Candle", count: 1})
    %{store: store}
  end

  defp room, do: [%{source: Unlimited, ref: "room", quantity: 1}]

  @tag scenario: "billing/FR-1964/S1"
  test "a booking takes a deposit", %{store: store} do
    {:ok, order} = OrderCore.place(store, room(), now: @now, pay: {:deposit, {:percent, 30}})
    assert order.due == 900
    {:ok, order} = OrderCore.start_payment(store, order.id)

    payment = %{status: :succeeded, amount: 900, currency: "USD", ref: "pay-1"}

    assert {:ok, %{state: :deposit_paid, paid: 900}} =
             OrderCore.payment_fetched(store, order.id, payment)

    assert {:ok, %{state: :fulfilled, paid: 900, received: 2100}} =
             OrderCore.fulfil(store, order.id)

    {:ok, capped} = OrderCore.place(store, room(), now: @now, pay: {:deposit, {:amount, 5000}})
    assert capped.due == 3000
  end

  @tag scenario: "billing/FR-1964/S2"
  test "an order paid on receipt is confirmed with its lines held", %{store: store} do
    candle = [%{source: Stock, ref: "candle", quantity: 1}]
    {:ok, order} = OrderCore.place(store, candle, now: @now, pay: :on_receipt)

    assert order.state == :confirmed
    assert order.paid == 0
    assert Stock.count(store, "candle") == 0
    assert {:error, {:invalid, :confirmed, :pay}} = OrderCore.start_payment(store, order.id)
    assert [] = OrderCore.release_due(store, DateTime.add(@now, 24 * 3600))

    assert {:ok, %{state: :fulfilled, received: 900}} = OrderCore.fulfil(store, order.id)
    assert Stock.count(store, "candle") == 0
  end
end
