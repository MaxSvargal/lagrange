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
end
