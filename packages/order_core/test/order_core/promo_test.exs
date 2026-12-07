defmodule OrderCore.PromoTest do
  use ExUnit.Case, async: true

  alias OrderCore.Promo
  alias OrderCore.Sources.Unlimited
  alias OrderCore.Store

  @now ~U[2026-12-07 12:00:00Z]

  setup do
    store = Store.Memory.start()
    :ok = Unlimited.put(store, "lesson", %{amount: 2000, currency: "USD", title: "Lesson"})
    %{store: store}
  end

  defp place(store, code, opts \\ []) do
    OrderCore.place(
      store,
      [%{source: Unlimited, ref: "lesson", quantity: 1}],
      Keyword.merge([now: @now, promo: code], opts)
    )
  end

  defp pay(store, order) do
    {:ok, order} = OrderCore.start_payment(store, order.id)
    payment = %{status: :succeeded, amount: order.due, currency: "USD", ref: "pay-" <> order.id}
    OrderCore.payment_fetched(store, order.id, payment)
  end

  @tag scenario: "billing/FR-1963/S1"
  test "the last use is spent once", %{store: store} do
    :ok = Promo.put(store, %{code: "LAST", kind: :percent, value: 10, max_uses: 1})

    orders =
      1..2
      |> Task.async_stream(fn _ -> place(store, "last") end, ordered: false)
      |> Enum.map(fn {:ok, {:ok, order}} -> order end)

    assert [discounted] = Enum.filter(orders, &(&1.promo == "LAST"))
    assert discounted.totals.discount == 200
    assert discounted.due == 1800

    assert [full] = Enum.filter(orders, &is_nil(&1.promo))
    assert full.due == 2000
    assert {:promo, "LAST", :used_up} in full.notes

    {:ok, _cancelled} = OrderCore.cancel(store, discounted.id)
    {:ok, again} = place(store, "LAST")
    assert again.promo == "LAST"
    {:ok, %{state: :paid}} = pay(store, again)

    {:ok, late} = place(store, "LAST")
    assert late.promo == nil
    assert {:promo, "LAST", :used_up} in late.notes
    assert Promo.uses(store, "last") == 1
  end

  @tag scenario: "billing/FR-1963/S2"
  test "a code outside its rules leaves the order at full price with its reason", %{
    store: store
  } do
    :ok = Promo.put(store, %{code: "OLD", kind: :amount, value: 500, ends_at: @now})
    :ok = Promo.put(store, %{code: "BIG", kind: :amount, value: 500, min_subtotal: 5000})
    :ok = Promo.put(store, %{code: "ONCE", kind: :percent, value: 50, per_buyer: 1})

    {:ok, first} = place(store, "ONCE", buyer: "ann@example.com")
    assert first.due == 1000
    {:ok, %{state: :paid}} = pay(store, first)

    for {code, reason, opts} <- [
          {"OLD", :expired, []},
          {"BIG", :below_minimum, []},
          {"ONCE", :already_used, [buyer: "ann@example.com"]},
          {"NONE", :unknown, []}
        ] do
      assert {:ok, order} = place(store, code, opts)
      assert order.promo == nil
      assert order.totals.discount == 0
      assert order.due == 2000
      assert {:promo, code, reason} in order.notes
    end

    assert {:ok, %{promo: "ONCE"}} = place(store, "ONCE", buyer: "bob@example.com")
  end
end
