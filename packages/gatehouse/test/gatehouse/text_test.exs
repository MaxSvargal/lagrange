defmodule Gatehouse.TextTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Text

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # "Hello" in Russian, as escapes so this file holds no Cyrillic.
  @word "\u{041F}\u{0440}\u{0438}\u{0432}\u{0435}\u{0442}"

  defp project(root, text, files) do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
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

  # The lines `Text.cyrillic?/1` matches while `fun` runs in this process; a
  # process cannot be its own tracer, so a collector keeps them.
  defp matched_lines(fun) do
    test = self()

    collector =
      spawn_link(fn ->
        receive do
          :lines -> send(test, {:lines, drain([])})
        end
      end)

    # A pattern on a module not loaded yet matches nothing.
    Code.ensure_loaded!(Text)
    :erlang.trace(test, true, [:call, :set_on_spawn, {:tracer, collector}])
    assert :erlang.trace_pattern({Text, :cyrillic?, 1}, true, [:local]) == 1

    result =
      try do
        fun.()
      after
        :erlang.trace(test, false, [:call, :set_on_spawn])
        :erlang.trace_pattern({Text, :cyrillic?, 1}, false, [:local])
      end

    ref = :erlang.trace_delivered(:all)
    assert_receive {:trace_delivered, :all, ^ref}
    send(collector, :lines)
    assert_receive {:lines, lines}
    {result, lines}
  end

  defp drain(lines) do
    receive do
      {:trace, _pid, :call, {Text, :cyrillic?, [line]}} -> drain([line | lines])
    after
      0 -> Enum.reverse(lines)
    end
  end

  describe "testing/FR-1056/S1" do
    @tag scenario: "testing/FR-1056/S1"
    test "testing/FR-1056/S1 same findings, and only a file with a Cyrillic lead byte is split",
         %{tmp_dir: root} do
      # U+0501 leads with 0xD4: a prefilter on 0xD0 and 0xD1 alone skips it.
      project(root, [cyrillic: :forbid], %{
        "docs/ascii.md" => "plain\nascii only\n",
        "docs/supplement.md" => "one\ntwo\n\u{0501} three\n",
        "docs/accents.md" => "cafe\u{0301} na\u{00EF}ve \u{4E2D}\u{6587} \u{1F600}\n",
        "assets/logo.bin" => <<0, 1, 2>> <> @word
      })

      {found, lines} = matched_lines(fn -> described(root) end)

      assert [finding] = found
      assert finding =~ "docs/supplement.md:3: cyrillic: Cyrillic text"
      assert lines == ["one", "two", "\u{0501} three", ""]
    end
  end

  @tag subject: "verification/FR-9189/S1"
  test "code: :warn warns on code paths alone and blocks nothing", %{tmp_dir: root} do
    project(root, [cyrillic: [code: :warn]], %{
      "lib/a.ex" => "# #{@word}\n",
      "packages/p/test/b_test.exs" => "x\n#{@word}\n",
      "docs/guide.md" => "#{@word}\n",
      "openspec/specs/x/spec.md" => "#{@word}\n",
      "packages/p/priv/text.txt" => "#{@word}\n"
    })

    found = Text.findings(root)

    assert Enum.map(found, &{&1.file, &1.line}) == [
             {"lib/a.ex", 1},
             {"packages/p/test/b_test.exs", 2}
           ]

    refute Enum.any?(found, &Gatehouse.Finding.blocks?(&1, true))
  end

  @tag subject: "verification/FR-1043/S1"
  test "the rule is off by default and when set to allow", %{tmp_dir: root} do
    project(root, [], %{"docs/guide.md" => "#{@word}\n"})
    assert Text.findings(root) == []

    project(root, [cyrillic: :allow], %{})
    assert Text.findings(root) == []
  end
end
