# protects: monitoring-console/FR-029 every visible string comes from the catalogue
defmodule LagrangeConsole.CatalogueTest do
  use ExUnit.Case, async: true

  @app Path.expand("../..", __DIR__)
  @ru Path.join(@app, "priv/gettext/ru/LC_MESSAGES/default.po")

  defp msgstrs(%Expo.Message.Singular{msgstr: msgstr}), do: [IO.iodata_to_binary(msgstr)]

  defp msgstrs(%Expo.Message.Plural{msgstr: msgstr}),
    do: msgstr |> Map.values() |> Enum.map(&IO.iodata_to_binary/1)

  defp msgid(%{msgid: msgid}), do: IO.iodata_to_binary(msgid)

  @tag scenario: "monitoring-console/FR-029/S1"
  @tag timeout: 600_000
  test "the catalogue is current and complete" do
    {out, status} =
      System.cmd("mix", ["gettext.extract", "--check-up-to-date"],
        cd: @app,
        stderr_to_stdout: true,
        env: [{"MIX_ENV", "dev"}]
      )

    assert status == 0, out

    po = Expo.PO.parse_file!(@ru)

    empty = for m <- po.messages, Enum.any?(msgstrs(m), &(String.trim(&1) == "")), do: msgid(m)
    fuzzy = for m <- po.messages, Expo.Message.has_flag?(m, "fuzzy"), do: msgid(m)
    obsolete = for m <- po.messages, m.obsolete, do: msgid(m)

    assert empty == [], "empty msgstr: #{inspect(empty)}"
    assert fuzzy == [], "fuzzy: #{inspect(fuzzy)}"
    assert obsolete == [], "obsolete: #{inspect(obsolete)}"

    pot =
      @app
      |> Path.join("priv/gettext/default.pot")
      |> Expo.PO.parse_file!()
      |> Map.fetch!(:messages)
      |> MapSet.new(&{&1.msgctxt && IO.iodata_to_binary(&1.msgctxt), msgid(&1)})

    ru = MapSet.new(po.messages, &{&1.msgctxt && IO.iodata_to_binary(&1.msgctxt), msgid(&1)})

    assert MapSet.difference(pot, ru) == MapSet.new(), "untranslated"
    assert MapSet.difference(ru, pot) == MapSet.new(), "not in the template"
  end

  @jargon [
    "\u0433\u0435\u0439\u0442",
    "\u043b\u0435\u0439\u043d",
    "\u0441\u043b\u043e\u0442",
    "\u043a\u043e\u043c\u043c\u0438\u0442",
    "\u0434\u0435\u043f\u043b\u043e\u0439",
    "\u043c\u0435\u0440\u0436",
    "\u043f\u0430\u0439\u043f\u043b\u0430\u0439\u043d",
    "\u0444\u0438\u0447\u0430",
    "\u0440\u0430\u043d\u043d\u0435\u0440",
    "\u0442\u043e\u043a\u0435\u043d"
  ]

  defp placeholders(text), do: ~r/%\{\w+\}/ |> Regex.scan(text) |> List.flatten() |> MapSet.new()

  @tag scenario: "monitoring-console/FR-031/S3"
  test "the Russian avoids the loop's jargon" do
    for m <- Expo.PO.parse_file!(@ru).messages, msgstr <- msgstrs(m) do
      lower = String.downcase(msgstr)
      id = msgid(m)

      assert Enum.filter(@jargon, &String.contains?(lower, &1)) == [],
             "jargon in the msgstr of #{inspect(id)}"

      refute msgstr =~ ~r/[\x{2013}\x{2014}]/u, "a dash in the msgstr of #{inspect(id)}"

      assert MapSet.subset?(placeholders(id), placeholders(msgstr)),
             "a placeholder of #{inspect(id)} is missing"
    end
  end
end
