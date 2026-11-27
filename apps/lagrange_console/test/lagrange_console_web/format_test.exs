# protects: monitoring-console/FR-030 dates, numbers, durations and counts read in the chosen language
defmodule LagrangeConsoleWeb.FormatTest do
  use ExUnit.Case, async: true

  alias LagrangeConsoleWeb.Format

  @po Path.expand("../../priv/gettext/ru/LC_MESSAGES/default.po", __DIR__)
  @at ~U[2026-11-19 14:05:00Z]

  defp po, do: Expo.PO.parse_file!(@po).messages

  defp message(msgid), do: Enum.find(po(), &(IO.iodata_to_binary(&1.msgid) == msgid))

  defp form(msgid, index), do: message(msgid).msgstr |> Map.fetch!(index) |> IO.iodata_to_binary()
  defp single(msgid), do: msgid |> message() |> Map.fetch!(:msgstr) |> IO.iodata_to_binary()

  defp put(text, bindings),
    do: Enum.reduce(bindings, text, fn {k, v}, acc -> String.replace(acc, "%{#{k}}", "#{v}") end)

  defp ru(fun), do: Gettext.with_locale(LagrangeConsoleWeb.Gettext, "ru", fun)
  defp en(fun), do: Gettext.with_locale(LagrangeConsoleWeb.Gettext, "en", fun)

  @tag scenario: "monitoring-console/FR-030/S1"
  test "a duration and a count in both languages" do
    assert en(fn ->
             Enum.map([60, 120, 300, 3600, 7200, 18_000, 129_600], &Format.duration/1)
           end) == ["1 min", "2 min", "5 min", "1 h", "2 h", "5 h", "1.5 d"]

    assert en(fn -> Format.usd(1234.5) end) == "$1234.50"
    assert en(fn -> Format.tokens(60_000) end) == "60 000"

    for {n, index} <- [{1, 0}, {2, 1}, {5, 2}, {11, 2}, {21, 0}, {22, 1}] do
      assert ru(fn -> Format.duration(n * 60) end) == put(form("%{count} min", index), count: n)
    end

    for {n, index} <- [{1, 0}, {2, 1}, {5, 2}, {21, 0}, {22, 1}] do
      assert ru(fn -> Format.duration(n * 3600) end) == put(form("%{count} h", index), count: n)
    end

    assert ru(fn -> Format.duration(129_600) end) == put(form("%{days} d", 1), days: "1,5")
    assert ru(fn -> Format.duration(475_200) end) == put(form("%{days} d", 1), days: "5,5")
    assert ru(fn -> Format.usd(1234.5) end) == put(single("$%{amount}"), amount: "1234,50")
    refute ru(fn -> Format.usd(1234.5) end) =~ "$"
    assert ru(fn -> Format.tokens(60_000) end) == "60\u00A0000"
  end

  @tag scenario: "monitoring-console/FR-030/S2"
  test "a day and time in both languages" do
    assert en(fn -> Format.day(@at) end) == "Nov 19 14:05"
    assert en(fn -> Format.date(@at) end) == "Nov 19"

    month = single("Nov")
    day = ru(fn -> Format.day(@at) end)

    assert day == put(single("%{month} %{day} %{time}"), month: month, day: 19, time: "14:05")
    assert ru(fn -> Format.date(@at) end) == put(single("%{month} %{day}"), month: month, day: 19)
    refute day =~ "Nov"
    assert month != "Nov"
  end
end
