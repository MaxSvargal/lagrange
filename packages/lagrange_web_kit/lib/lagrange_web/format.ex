defmodule LagrangeWeb.Format do
  @moduledoc """
  How the web layer prints a moment and a number. One form everywhere:
  `26 September 2026` for a day, `26 September 2026, 14:05 UTC` for a time on
  it, `1,234.50` for money or a quantity (`1 234,50` to a Russian reader),
  rounded half up when `decimal/2` is given a number of places.

  Day before a named month, so it cannot be misread as month/day, and the
  month's name goes through `gettext` so a translation carries it. A number
  takes the separators of the Gettext locale `LagrangeWeb.Live.LocaleHook`
  sets (`web-shell/FR-413`).
  """
  @moduledoc tier: :public
  use Gettext, backend: LagrangeWeb.Gettext

  @doc "A day: `26 September 2026`."
  @spec date(Calendar.date()) :: String.t()
  def date(day), do: Calendar.strftime(day, "%-d %B %Y", month_names: &month_name/1)

  @doc "A time on a day, in UTC: `26 September 2026, 14:05 UTC`."
  @spec moment(Calendar.datetime()) :: String.t()
  def moment(at), do: Calendar.strftime(at, "%-d %B %Y, %H:%M UTC", month_names: &month_name/1)

  @separators %{"ru" => {"\u00A0", ","}}

  @doc false
  @spec decimal(Decimal.t() | number() | nil, non_neg_integer() | nil) :: String.t()
  def decimal(nil, _places), do: ""

  def decimal(value, places) do
    value = Decimal.new(value)
    value = if places, do: Decimal.round(value, places, :half_up), else: value
    {group, mark} = Map.get(@separators, Gettext.get_locale(LagrangeWeb.Gettext), {",", "."})
    {sign, digits} = split_sign(Decimal.to_string(value, :normal))

    case String.split(digits, ".") do
      [whole] -> sign <> grouped(whole, group)
      [whole, fraction] -> sign <> grouped(whole, group) <> mark <> fraction
    end
  end

  defp split_sign("-" <> digits), do: {"-", digits}
  defp split_sign(digits), do: {"", digits}

  defp grouped(whole, group) do
    whole
    |> String.graphemes()
    |> Enum.reverse()
    |> Enum.chunk_every(3)
    |> Enum.reverse()
    |> Enum.map_join(group, &(&1 |> Enum.reverse() |> Enum.join()))
  end

  defp month_name(1), do: gettext("January")
  defp month_name(2), do: gettext("February")
  defp month_name(3), do: gettext("March")
  defp month_name(4), do: gettext("April")
  defp month_name(5), do: gettext("May")
  defp month_name(6), do: gettext("June")
  defp month_name(7), do: gettext("July")
  defp month_name(8), do: gettext("August")
  defp month_name(9), do: gettext("September")
  defp month_name(10), do: gettext("October")
  defp month_name(11), do: gettext("November")
  defp month_name(12), do: gettext("December")
end
