defmodule LagrangeWeb.Format do
  @moduledoc """
  How the web layer prints a moment. One form everywhere: `26 September 2026`
  for a day, `26 September 2026, 14:05 UTC` for a time on it.

  Day before a named month, so it cannot be misread as month/day, and the
  month's name goes through `gettext` so a translation carries it.
  """
  @moduledoc tier: :public
  use Gettext, backend: LagrangeWeb.Gettext

  @doc "A day: `26 September 2026`."
  @spec date(Calendar.date()) :: String.t()
  def date(day), do: Calendar.strftime(day, "%-d %B %Y", month_names: &month_name/1)

  @doc "A time on a day, in UTC: `26 September 2026, 14:05 UTC`."
  @spec moment(Calendar.datetime()) :: String.t()
  def moment(at), do: Calendar.strftime(at, "%-d %B %Y, %H:%M UTC", month_names: &month_name/1)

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
