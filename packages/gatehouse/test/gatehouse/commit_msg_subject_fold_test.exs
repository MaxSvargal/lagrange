# protects: verification/FR-1208 - an overlong subject is folded into the
# body by commit-msg-repair instead of being refused.
defmodule Gatehouse.CommitMsgSubjectFoldTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @repair Path.expand("../../priv/githooks/commit-msg-repair", __DIR__)

  defp repair(dir, message) do
    path = Path.join(dir, "MSG")
    File.write!(path, message)
    {_, 0} = System.cmd("sh", [@repair, path], stderr_to_stdout: true)
    File.read!(path)
  end

  defp words(text), do: String.split(text)

  @tag subject: "verification/FR-1208/S1"
  test "an 85-character subject is folded above the body", %{tmp_dir: dir} do
    subject =
      "Add the reader for the staging mirror so the loop can see every verdict now ok yes"

    assert String.length(subject) in 80..90
    typed = subject <> "\n\nA paragraph as typed.\nSecond line.\n"

    out = repair(dir, typed)
    [new_subject, blank, folded, blank2 | rest] = String.split(out, "\n")

    assert String.length(new_subject) <= 72
    assert String.ends_with?(new_subject, " ...")
    assert blank == ""
    assert String.starts_with?(folded, "...")
    assert blank2 == ""
    assert rest == ["A paragraph as typed.", "Second line.", ""]
    assert words(String.replace(out, "...", "")) == words(typed)
    assert Enum.all?(String.split(out, "\n"), &(String.length(&1) <= 72))
  end

  @tag subject: "verification/FR-1208/S1"
  test "a subject-only message is folded too", %{tmp_dir: dir} do
    subject = String.duplicate("word ", 17) <> "end"
    out = repair(dir, subject <> "\n")
    [new_subject, "", folded | _] = String.split(out, "\n")
    assert String.length(new_subject) <= 72
    assert String.ends_with?(new_subject, " ...")
    assert String.starts_with?(folded, "...")
  end

  @tag subject: "verification/FR-1208/S2"
  test "one long token is left as typed", %{tmp_dir: dir} do
    typed = "X" <> String.duplicate("x", 89) <> "\n"
    assert repair(dir, typed) == typed
  end

  @tag subject: "verification/FR-1208/S3"
  test "a merge subject is left as typed", %{tmp_dir: dir} do
    subject =
      "Merge branch '" <> String.duplicate("a", 40) <> "' into " <> String.duplicate("b", 20)

    assert String.length(subject) >= 80
    typed = subject <> "\n"
    assert repair(dir, typed) == typed
  end
end
