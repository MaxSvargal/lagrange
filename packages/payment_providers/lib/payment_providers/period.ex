defmodule PaymentProviders.Period do
  @moduledoc """
  Subscription periods: a monthly period ends on its
  anchor's day of the month, clamped to the month's last day, and a yearly
  one on the anchor's day a year on. Times are UTC.
  """
  @moduledoc tier: :public

  @type interval :: String.t()

  @doc "`anchor` moved `n` intervals on, its day clamped to the month's last."
  @spec shift(DateTime.t(), non_neg_integer(), interval()) :: DateTime.t()
  def shift(%DateTime{} = anchor, n, interval) when is_integer(n) and n >= 0 do
    months = n * months(interval)
    total = anchor.year * 12 + (anchor.month - 1) + months
    year = div(total, 12)
    month = rem(total, 12) + 1
    day = min(anchor.day, :calendar.last_day_of_the_month(year, month))
    %{anchor | year: year, month: month, day: day}
  end

  @doc "The first period end of `anchor`'s schedule strictly after `at`."
  @spec following(DateTime.t(), DateTime.t(), interval()) :: DateTime.t()
  def following(%DateTime{} = anchor, %DateTime{} = at, interval) do
    guess = max(div(months_between(anchor, at), months(interval)), 0)
    first_after(anchor, at, interval, guess)
  end

  defp first_after(anchor, at, interval, n) do
    candidate = shift(anchor, n, interval)

    if DateTime.compare(candidate, at) == :gt,
      do: candidate,
      else: first_after(anchor, at, interval, n + 1)
  end

  defp months_between(from, to), do: (to.year - from.year) * 12 + (to.month - from.month)

  defp months("year"), do: 12
  defp months(_month), do: 1
end
