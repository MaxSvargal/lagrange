defmodule Gatehouse.TextTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Text

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # "Hello" in Russian, as escapes so this file holds no Cyrillic.
  @word "\u{041F}\u{0440}\u{0438}\u{0432}\u{0435}\u{0442}"

  defp project(root, text, files) do
    {_, 0} = System.cmd("git", ["init", "-q"], cd: root)
    File.write!(Path.join(root, ".gatehouse.exs"), inspect([text: text], limit: :infinity))

    for {rel, body} <- files do
      path = Path.join(root, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end

    root
  end

  defp described(root), do: root |> Text.findings() |> Enum.map(&Gatehouse.Finding.describe/1)

  @tag subject: "verification/FR-1040/S1"
  test "a Cyrillic line outside the allowlist is named by file and line", %{tmp_dir: root} do
    project(root, [cyrillic: :forbid], %{
      "docs/guide.md" => "# Guide\n\nplain\n#{@word} world\n",
      "lib/clean.ex" => "defmodule Clean, do: \"cafe\u{0301}\"\n"
    })

    assert [finding] = described(root)
    assert finding =~ "docs/guide.md:4: cyrillic: Cyrillic text"
  end

  @tag subject: "verification/FR-1040/S2"
  test "an untracked new file is read, and a binary file is not", %{tmp_dir: root} do
    project(root, [cyrillic: :forbid], %{
      "notes/new.md" => "#{@word}\n",
      "assets/logo.bin" => <<0, 1, 2>> <> @word
    })

    assert [finding] = described(root)
    assert finding =~ "notes/new.md:1"
  end

  @tag subject: "verification/FR-1042/S1"
  test "an allowlisted file passes, and an entry without a reason is refused", %{tmp_dir: root} do
    project(
      root,
      [
        cyrillic: :forbid,
        allow: [
          {"priv/gettext/ru/**/*.po",
           "moves out by ship-russian-translations-as-a-locale-package"},
          {"docs/**", " "}
        ]
      ],
      %{
        "priv/gettext/ru/LC_MESSAGES/default.po" => "msgstr \"#{@word}\"\n",
        "docs/a.md" => "#{@word}\n"
      }
    )

    found = described(root)

    refute Enum.any?(found, &(&1 =~ "default.po"))
    assert Enum.any?(found, &(&1 =~ ~s(text.allow entry {"docs/**", " "})))
    assert Enum.any?(found, &(&1 =~ "docs/a.md:1"))
  end

  @tag subject: "verification/FR-1042/S2"
  test "an entry that covers no Cyrillic any more is named for removal", %{tmp_dir: root} do
    project(
      root,
      [cyrillic: :forbid, allow: [{"priv/gettext/ru/**", "moves out by a change"}]],
      %{"priv/gettext/ru/LC_MESSAGES/default.po" => "msgstr \"Hello\"\n"}
    )

    assert [finding] = described(root)
    assert finding =~ "covers `priv/gettext/ru/**`, which holds no Cyrillic now"
  end

  @tag subject: "verification/FR-1043/S1"
  test "the rule is off by default and when set to allow", %{tmp_dir: root} do
    project(root, [], %{"docs/guide.md" => "#{@word}\n"})
    assert Text.findings(root) == []

    project(root, [cyrillic: :allow], %{})
    assert Text.findings(root) == []
  end
end
