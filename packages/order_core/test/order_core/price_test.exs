defmodule OrderCore.PriceTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias OrderCore.{Line, Price}

  defmodule Catalog do
    @behaviour OrderCore.Source

    @impl true
    def price("candle", _opts), do: {:ok, %{amount: 900, currency: "USD"}, "Candle"}
    def price(_ref, _opts), do: {:error, :unavailable}

    @impl true
    def hold(_ref, _quantity, _order_id, _tx), do: :ok

    @impl true
    def confirm(_ref, _quantity, _order_id, _tx), do: :ok

    @impl true
    def release(_ref, _quantity, _order_id, _tx), do: :ok
  end

  @tag scenario: "billing/FR-1961/S1"
  test "a price the buyer sends is ignored" do
    assert {:ok, line} =
             Line.from_source(%{source: Catalog, ref: "candle", quantity: 1, price: 1})

    assert %Line{unit: 900, title: "Candle", currency: "USD", quantity: 1} = line
    assert %{subtotal: 900, total: 900} = Price.total([line], [])
    assert {:error, :unavailable} = Line.from_source(%{source: Catalog, ref: "soap", quantity: 1})
  end

  defp line do
    gen all(
          ref <- member_of(~w(a b c d e)),
          unit <- integer(0..100_000),
          quantity <- integer(1..5)
        ) do
      %Line{
        source: Catalog,
        ref: ref,
        unit: unit,
        quantity: quantity,
        currency: "USD",
        title: ref
      }
    end
  end

  defp promo do
    one_of([
      constant(nil),
      map({integer(0..100), applies_to()}, fn {v, a} ->
        %{kind: :percent, value: v, applies_to: a}
      end),
      map({integer(0..200_000), applies_to()}, fn {v, a} ->
        %{kind: :amount, value: v, applies_to: a}
      end),
      constant(%{kind: :free_delivery, value: 0, applies_to: :all})
    ])
  end

  defp applies_to, do: one_of([constant(:all), list_of(member_of(~w(a b c d e)), min_length: 1)])

  defp delivery do
    one_of([
      constant(nil),
      map(integer(0..2_000), &{:flat, &1}),
      map({integer(0..2_000), integer(0..300_000)}, fn {r, t} -> {:free_above, r, t} end)
    ])
  end

  defp eligible(lines, :all), do: Enum.sum(for l <- lines, do: l.unit * l.quantity)

  defp eligible(lines, refs),
    do: Enum.sum(for l <- lines, l.ref in refs, do: l.unit * l.quantity)

  defp half_up(n, d), do: Decimal.div(n, d) |> Decimal.round(0, :half_up) |> Decimal.to_integer()

  @tag scenario: "billing/FR-1961/S2"
  property "totals add up" do
    check all(
            lines <- list_of(line(), min_length: 1, max_length: 8),
            promo <- promo(),
            delivery <- delivery(),
            max_runs: 500
          ) do
      adjustments = [promo: promo, delivery: delivery]

      %{subtotal: subtotal, discount: discount, delivery: fee, total: total} =
        Price.total(lines, adjustments)

      assert subtotal == Enum.sum(for l <- lines, do: l.unit * l.quantity)
      assert total == subtotal - discount + fee
      assert total >= 0
      assert discount <= subtotal

      case promo do
        %{kind: :percent, value: v, applies_to: a} ->
          assert discount == half_up(eligible(lines, a) * v, 100)

        %{kind: :amount, value: v, applies_to: a} ->
          assert discount == min(v, eligible(lines, a))

        _ ->
          assert discount == 0
      end
    end
  end
end
