defmodule Gatehouse.CommitMsgTextTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.expand("../../priv/githooks/commit-msg-text", __DIR__)
  # "Fix the bug" in Russian, as escapes so this file holds no Cyrillic.
  @russian "\u{0418}\u{0441}\u{043F}\u{0440}\u{0430}\u{0432}\u{0438}\u{0442}\u{044C} \u{043E}\u{0448}\u{0438}\u{0431}\u{043A}\u{0443}"

  defp checkout(root, text) do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    File.write!(Path.join(root, ".gatehouse.exs"), inspect(text: text))
    root
  end

  defp hook(root, message) do
    file = Path.join(root, "MSG")
    File.write!(file, message)
    System.cmd("sh", [@script, file], cd: root, stderr_to_stdout: true)
  end

  @tag subject: "verification/FR-1041/S1"
  test "a Cyrillic subject is refused with the line, not a byte length", %{tmp_dir: root} do
    checkout(root, cyrillic: :forbid)

    {out, status} = hook(root, @russian <> "\n\nBody in English.\n")

    assert status == 1
    assert out =~ "the message holds Cyrillic on line 1; write it in English"
    refute out =~ "characters"
  end

  @tag subject: "verification/FR-1041/S2"
  test "a Cyrillic body line is refused and an English message passes", %{tmp_dir: root} do
    checkout(root, cyrillic: :forbid)

    assert {out, 1} = hook(root, "Fix the bug\n\nWhy:\n" <> @russian <> "\n")
    assert out =~ "on line 4"

    # Letters at the top of the Cyrillic block: U+049B and U+04D9.
    assert {_, 1} = hook(root, "Fix the bug\n\nName: \u{049B}\u{04D9}\n")

    assert {"", 0} = hook(root, "Fix the bug\n\nCafe, naive, 50 \u{20AC}.\n")
  end

  @tag subject: "verification/FR-1043/S2"
  test "with the rule off a Cyrillic message passes", %{tmp_dir: root} do
    checkout(root, cyrillic: :allow)
    assert {"", 0} = hook(root, @russian <> "\n")
  end
end
