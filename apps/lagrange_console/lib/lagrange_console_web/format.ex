defmodule LagrangeConsoleWeb.Format do
  @moduledoc """
  Durations, counts, numbers, money and days in the current language
  (`monitoring-console/FR-030`). English prints what the console printed
  before; Russian takes a decimal comma, thousands joined by a no-break
  space, month names in the genitive and the plural forms of the catalogue.
  A fractional count takes the form `n = 2` chooses, the genitive singular
  in Russian.
  """
  use Gettext, backend: LagrangeConsoleWeb.Gettext

  @fraction 2

  defp ru?, do: Gettext.get_locale(LagrangeConsoleWeb.Gettext) == "ru"

  @doc "`n` with `places` decimals: `1.5`, or `1,5` in Russian."
  @spec decimal(number(), non_neg_integer()) :: String.t()
  def decimal(n, places) do
    text = :erlang.float_to_binary(n / 1, decimals: places)
    if ru?(), do: String.replace(text, ".", ","), else: text
  end

  @doc "`n` rounded and grouped by thousands: `60 000`, joined by a no-break space in Russian."
  @spec tokens(number()) :: String.t()
  def tokens(n) do
    space = if ru?(), do: "\u00A0", else: " "

    n
    |> round()
    |> Integer.to_string()
    |> String.reverse()
    |> String.replace(~r/(\d{3})(?=\d)/, "\\1" <> space)
    |> String.reverse()
  end

  @doc "A tokens figure with its unit."
  @spec tokens_with_unit(number()) :: String.t()
  def tokens_with_unit(n),
    do: ngettext("%{amount} token", "%{amount} tokens", round(n), amount: tokens(n))

  @doc "How long `seconds` is: minutes under an hour, hours under a day, else days to one decimal."
  @spec duration(number() | nil) :: String.t()
  def duration(nil), do: "-"

  def duration(seconds) when seconds < 3600,
    do: ngettext("%{count} min", "%{count} min", div(round(seconds), 60))

  def duration(seconds) when seconds < 86_400,
    do: ngettext("%{count} h", "%{count} h", round(seconds / 3600))

  def duration(seconds),
    do: ngettext("%{days} d", "%{days} d", @fraction, days: decimal(seconds / 86_400, 1))

  @doc "`seconds` as whole minutes."
  @spec minutes(number() | nil) :: String.t()
  def minutes(nil), do: "-"
  def minutes(seconds), do: ngettext("%{count} min", "%{count} min", round(seconds / 60))

  @doc "`seconds` as whole seconds."
  @spec seconds(number() | nil) :: String.t()
  def seconds(nil), do: "-"
  def seconds(s), do: ngettext("%{count} s", "%{count} s", round(s))

  @doc "`seconds` to one decimal."
  @spec seconds_fraction(number() | nil) :: String.t()
  def seconds_fraction(nil), do: "-"
  def seconds_fraction(s), do: gettext("%{amount} s", amount: decimal(s, 1))

  @doc "`hours` to one decimal."
  @spec hours(number()) :: String.t()
  def hours(hours), do: gettext("%{amount} h", amount: decimal(hours, 1))

  @doc "`bytes` in whole gigabytes."
  @spec gb(number()) :: String.t()
  def gb(bytes), do: gettext("%{amount} GB", amount: round(bytes / 1.0e9))

  @doc "`mb` in whole megabytes."
  @spec mb(number()) :: String.t()
  def mb(mb), do: gettext("%{amount} MB", amount: round(mb))

  @doc "`share` as a whole percentage."
  @spec percent(number() | nil) :: String.t()
  def percent(nil), do: "-"
  def percent(share), do: gettext("%{amount}%", amount: round(share * 100))

  @doc "Dollars with two decimals: `$1234.50`, or the amount and the word for dollars in Russian."
  @spec usd(number()) :: String.t()
  def usd(n), do: gettext("$%{amount}", amount: decimal(n, 2))

  @doc "How long until `at` from `now`, in minutes or hours."
  @spec until(DateTime.t(), DateTime.t()) :: String.t()
  def until(at, now) do
    seconds = DateTime.diff(at, now)

    cond do
      seconds <= 0 -> gettext("overdue")
      seconds < 5400 -> ngettext("in %{count} min", "in %{count} min", round(seconds / 60))
      true -> gettext("in %{hours} h", hours: decimal(seconds / 3600, 1))
    end
  end

  @doc "How long ago `at` was from `now`."
  @spec ago(DateTime.t(), DateTime.t()) :: String.t()
  def ago(at, now), do: gettext("%{age} ago", age: duration(max(DateTime.diff(now, at), 0)))

  @doc "`at` as a day and time: `Nov 19 14:05`, or `19 November, 14:05` with the month in the genitive."
  @spec day(DateTime.t() | nil) :: String.t()
  def day(nil), do: "-"

  def day(at),
    do:
      gettext("%{month} %{day} %{time}",
        month: month(at.month),
        day: at.day,
        time: Calendar.strftime(at, "%H:%M")
      )

  @doc "`date` as a day: `Nov 19`."
  @spec date(Date.t() | DateTime.t()) :: String.t()
  def date(date), do: gettext("%{month} %{day}", month: month(date.month), day: date.day)

  defp month(1), do: gettext("Jan")
  defp month(2), do: gettext("Feb")
  defp month(3), do: gettext("Mar")
  defp month(4), do: gettext("Apr")
  defp month(5), do: gettext("May")
  defp month(6), do: gettext("Jun")
  defp month(7), do: gettext("Jul")
  defp month(8), do: gettext("Aug")
  defp month(9), do: gettext("Sep")
  defp month(10), do: gettext("Oct")
  defp month(11), do: gettext("Nov")
  defp month(12), do: gettext("Dec")
end
