defmodule OrderCore.HoldsTest do
  use ExUnit.Case, async: true

  alias OrderCore.Sources.Stock
  alias OrderCore.Store

  defmodule Refunds do
    def refund(ref, money, key) do
      send(self(), {:refund, ref, money, key})
      {:ok, "re_" <> ref}
    end
  end

  @now ~U[2026-12-07 12:00:00Z]

  setup do
    store = Store.Memory.start()
    :ok = Stock.put(store, "candle", %{amount: 900, currency: "USD", title: "Candle", count: 1})
    %{store: store}
  end

  defp candle, do: [%{source: Stock, ref: "candle", quantity: 1}]

  defp place(store, opts \\ []),
    do: OrderCore.place(store, candle(), Keyword.merge([now: @now], opts))

  defp paid(order),
    do: %{status: :succeeded, amount: order.due, currency: "USD", ref: "pay-" <> order.id}

  @tag scenario: "billing/FR-1962/S1"
  test "the last item is sold once", %{store: store} do
    results =
      1..100
      |> Task.async_stream(fn _ -> place(store) end, max_concurrency: 100, ordered: false)
      |> Enum.map(fn {:ok, result} -> result end)

    assert [{:ok, %{state: :placed}}] = for({:ok, _} = ok <- results, do: ok)
    assert Enum.count(results, &(&1 == {:error, {:sold_out, "candle"}})) == 99
    assert Stock.count(store, "candle") == 0
  end

  @tag scenario: "billing/FR-1962/S2"
  test "an unpaid order gives its item back after 30 minutes", %{store: store} do
    {:ok, order} = place(store)
    {:ok, order} = OrderCore.start_payment(store, order.id)
    assert order.state == :awaiting_payment

    assert [] = OrderCore.release_due(store, DateTime.add(@now, 29 * 60))
    assert Stock.count(store, "candle") == 0

    assert [%{id: id, state: :released}] =
             OrderCore.release_due(store, DateTime.add(@now, 30 * 60))

    assert id == order.id
    assert Stock.count(store, "candle") == 1
    assert [] = OrderCore.release_due(store, DateTime.add(@now, 31 * 60))
  end

  @tag scenario: "billing/FR-1962/S3"
  test "a late payment for an item sold to another buyer is refunded once", %{store: store} do
    {:ok, late} = place(store)
    {:ok, late} = OrderCore.start_payment(store, late.id)
    [_released] = OrderCore.release_due(store, DateTime.add(@now, 30 * 60))
    {:ok, _other} = place(store)

    assert {:ok, %{state: :released}} =
             OrderCore.payment_fetched(store, late.id, paid(late), provider: Refunds)

    assert_received {:refund, "pay-" <> _, %{amount: 900, currency: "USD"}, _key}

    assert {:ok, %{state: :released}} =
             OrderCore.payment_fetched(store, late.id, paid(late), provider: Refunds)

    refute_received {:refund, _, _, _}
    assert Stock.count(store, "candle") == 0
  end

  @tag scenario: "billing/FR-1962/S4"
  test "a late payment takes its item again while it is in stock", %{store: store} do
    {:ok, late} = place(store)
    {:ok, late} = OrderCore.start_payment(store, late.id)
    [_released] = OrderCore.release_due(store, DateTime.add(@now, 30 * 60))

    assert {:ok, %{state: :paid}} =
             OrderCore.payment_fetched(store, late.id, paid(late), provider: Refunds)

    refute_received {:refund, _, _, _}
    assert Stock.count(store, "candle") == 0
    assert {:error, {:sold_out, "candle"}} = place(store)
  end
end
