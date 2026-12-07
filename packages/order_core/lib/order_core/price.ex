defmodule OrderCore.Price do
  @moduledoc """
  An order's total: the line subtotals, then one promo code, then
  delivery, in the currency's minor unit (`billing/FR-1961`).

  Adjustments:

    * `:promo` - `%{kind: :percent | :amount | :free_delivery, value:,
      applies_to: :all | [ref]}`, or `nil`;
    * `:delivery` - `{:flat, rate}`, `{:free_above, rate, threshold}` (free
      when the goods after the discount reach `threshold`), or `nil`.
  """

  alias OrderCore.Line

  @type totals :: %{
          currency: String.t() | nil,
          subtotal: non_neg_integer(),
          discount: non_neg_integer(),
          delivery: non_neg_integer(),
          total: non_neg_integer()
        }

  @spec total([Line.t()], keyword()) :: totals()
  def total(lines, adjustments) do
    currency = currency(lines)
    subtotal = lines |> Enum.map(&Line.subtotal/1) |> Enum.sum()
    promo = adjustments[:promo]
    discount = discount(promo, lines)
    delivery = delivery(adjustments[:delivery], promo, subtotal - discount)

    %{
      currency: currency,
      subtotal: subtotal,
      discount: discount,
      delivery: delivery,
      total: subtotal - discount + delivery
    }
  end

  @doc "A deposit of `total`: a fixed amount or a percentage, never above the total."
  @spec deposit(non_neg_integer(), {:percent, non_neg_integer()} | {:amount, non_neg_integer()}) ::
          non_neg_integer()
  def deposit(total, {:percent, percent}), do: min(percent(total, percent), total)
  def deposit(total, {:amount, amount}), do: min(amount, total)

  @doc "`amount * percent / 100`, rounded half up."
  @spec percent(non_neg_integer(), non_neg_integer()) :: non_neg_integer()
  def percent(amount, percent), do: div(amount * percent * 2 + 100, 200)

  defp currency([]), do: nil

  defp currency([%Line{currency: currency} | rest]) do
    if Enum.all?(rest, &(&1.currency == currency)),
      do: currency,
      else: raise(ArgumentError, "an order's lines share one currency")
  end

  defp discount(nil, _lines), do: 0
  defp discount(%{kind: :free_delivery}, _lines), do: 0

  defp discount(%{kind: :percent, value: value} = promo, lines),
    do: percent(eligible(lines, promo), value)

  defp discount(%{kind: :amount, value: value} = promo, lines),
    do: min(value, eligible(lines, promo))

  defp eligible(lines, promo) do
    refs = Map.get(promo, :applies_to, :all)
    for(line <- lines, refs == :all or line.ref in refs, do: Line.subtotal(line)) |> Enum.sum()
  end

  defp delivery(_delivery, %{kind: :free_delivery}, _goods), do: 0
  defp delivery(nil, _promo, _goods), do: 0
  defp delivery({:flat, rate}, _promo, _goods), do: rate
  defp delivery({:free_above, _rate, threshold}, _promo, goods) when goods >= threshold, do: 0
  defp delivery({:free_above, rate, _threshold}, _promo, _goods), do: rate
end
