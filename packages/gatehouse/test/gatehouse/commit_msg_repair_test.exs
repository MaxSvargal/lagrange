# protects: verification/FR-1100 - the commit-msg hook repairs a message's
# layout in place and still refuses what needs judgment.
defmodule Gatehouse.CommitMsgRepairTest do
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture, only: [git!: 2, put!: 3]

  @moduletag :tmp_dir

  @repo Path.expand("../../../..", __DIR__)
  @hook Path.join(@repo, ".githooks/commit-msg")
  @priv Path.expand("../../priv", __DIR__)
  @scripts ~w(commit-msg-repair commit-msg-text fix-line)
  @author ["-c", "user.name=t", "-c", "user.email=t@t"]

  # The hook is protected from the lane: until a person wires the repair
  # into it (SCR-001 of remove-the-places-agents-get-stuck), these
  # scenarios cannot pass, so they wait rather than fail the suite.
  @external_resource @hook
  unless File.read!(@hook) =~ "commit-msg-repair" do
    @moduletag skip: "SCR-001: .githooks/commit-msg does not call commit-msg-repair yet"
  end

  # A repository whose hooks are Lagrange's own, as `mix setup` installs
  # them, with gatehouse's scripts at the path the hook calls.
  defp fixture(root) do
    git!(root, ["init", "-q", "-b", "main"])
    put!(root, ".githooks/commit-msg", File.read!(@hook))

    File.chmod!(Path.join(root, ".githooks/commit-msg"), 0o755)

    for script <- @scripts do
      rel = "packages/gatehouse/priv/githooks/#{script}"
      put!(root, rel, File.read!(Path.join([@priv, "githooks", script])))
      File.chmod!(Path.join(root, rel), 0o755)
    end

    put!(
      root,
      "packages/gatehouse/priv/refusal_fixes.tsv",
      File.read!(Path.join(@priv, "refusal_fixes.tsv"))
    )

    put!(root, ".gatehouse.exs", inspect(text: [cyrillic: :forbid]))

    git!(root, ["config", "core.hooksPath", ".githooks"])
    git!(root, ["add", "-A"])
    git!(root, @author ++ ["commit", "-q", "--no-verify", "-m", "Base"])
    root
  end

  defp commit(root, message) do
    put!(root, "file.txt", message)
    git!(root, ["add", "file.txt"])
    msg = Path.join(root, "MSG")
    File.write!(msg, message)
    System.cmd("git", @author ++ ["commit", "-q", "-F", msg], cd: root, stderr_to_stdout: true)
  end

  defp head_message(root), do: git!(root, ["log", "-1", "--format=%B"])

  defp words(text), do: String.split(text)

  defp col(n, word \\ "word") do
    Stream.cycle([word])
    |> Enum.reduce_while("", fn w, acc ->
      next = if acc == "", do: w, else: acc <> " " <> w
      if String.length(next) > n, do: {:halt, acc}, else: {:cont, next}
    end)
    |> String.pad_trailing(n, "x")
  end

  @tag subject: "verification/FR-1100/S1"
  test "a lowercase subject with a period and a wide paragraph are repaired", %{tmp_dir: root} do
    fixture(root)
    paragraph = col(80) <> "\n" <> "and a second line that continues the paragraph"
    typed = "fix the parser.\n\n" <> paragraph <> "\n"

    assert {out, 0} = commit(root, typed)

    message = head_message(root)
    [subject | _] = String.split(message, "\n")
    assert subject == "Fix the parser"
    assert Enum.all?(String.split(message, "\n"), &(String.length(&1) <= 72))
    assert words(message) == words("Fix the parser\n\n" <> paragraph)
    assert out =~ "repaired: subject capitalised"
    assert out =~ "repaired: final period dropped from the subject"
    assert out =~ "repaired: body rewrapped at 72"
  end

  @tag subject: "verification/FR-1100/S2"
  test "trailers, indented lines and a URL line are kept as typed", %{tmp_dir: root} do
    fixture(root)
    trailer = "Reviewed-by: " <> col(67, "Name")
    indented = "    " <> col(76, "code")
    url = "see https://example.com/" <> String.duplicate("a", 70) <> " for it"
    typed = "Keep the layout\n\nA short paragraph.\n\n#{indented}\n\n#{url}\n\n#{trailer}\n"

    assert String.length(trailer) == 80
    assert String.length(indented) == 80
    assert {out, 0} = commit(root, typed)

    lines = String.split(head_message(root), "\n")
    assert trailer in lines
    assert indented in lines
    assert url in lines
    refute out =~ "repaired"
  end

  @tag subject: "verification/FR-1100/S3"
  test "a long subject and a past-tense subject are refused unchanged", %{tmp_dir: root} do
    fixture(root)

    for {typed, finding} <- [
          {col(80, "Shorten") <> "\n", "subject is 80 characters"},
          {"Added a thing\n", "subject opens with \"Added\""}
        ] do
      assert {out, 1} = commit(root, typed)
      assert out =~ finding
      assert File.read!(Path.join(root, ".git/COMMIT_EDITMSG")) == typed
      assert out |> String.trim_trailing() |> String.split("\n") |> List.last() =~ ~r/^fix: \S/
    end
  end
end
