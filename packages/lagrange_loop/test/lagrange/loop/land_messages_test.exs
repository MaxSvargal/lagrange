# protects: verification/FR-1426 a loop landing refuses a branch whose commit messages hold Cyrillic, naming the sha and the line, before it merges
defmodule Lagrange.Loop.LandMessagesTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.{Git, Land}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Built from code points so this file holds no Cyrillic.
  @russian <<0x041F::utf8, 0x0440::utf8, 0x0438::utf8, 0x0432::utf8, 0x0435::utf8, 0x0442::utf8>>

  setup %{tmp_dir: dir} do
    root = Path.join(dir, "root")
    git!(dir, ["init", "-q", "-b", "main", root])
    File.write!(Path.join(root, "a.txt"), "a")
    File.write!(Path.join(root, ".gatehouse.exs"), inspect(text: [cyrillic: :forbid]))
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Old " <> @russian])
    git!(root, ["switch", "-q", "--detach"])

    wt = Path.join(dir, "wt")
    git!(root, ["worktree", "add", "-q", "-b", "loop/c/x", wt, "main"])
    {:ok, root: root, wt: wt}
  end

  defp commit(wt, file, message) do
    File.write!(Path.join(wt, file), file)
    git!(wt, ["add", "-A"])
    git!(wt, ["commit", "-q", "-m", message])
    git!(wt, ["rev-parse", "HEAD"])
  end

  defp land(ctx, opts \\ []),
    do: Land.land(ctx.root, ctx.wt, "loop/c/x", "main", Keyword.put_new(opts, :subject, "c"))

  @tag scenario: "verification/FR-1426/S1"
  test "English messages land and the old history is not judged", ctx do
    commit(ctx.wt, "c.txt", "c: task 1.1\n\nChange: c")
    assert {:ok, m} = land(ctx)
    assert git!(ctx.root, ["rev-parse", "refs/heads/main"]) == m
  end

  @tag scenario: "verification/FR-1426/S2"
  test "a Russian quote in a person trailer stops the landing with sha and line", ctx do
    sha = commit(ctx.wt, "c.txt", "Approve c\n\nPerson: " <> @russian)
    base = git!(ctx.root, ["rev-parse", "refs/heads/main"])

    assert {:error, :gate, [finding]} = land(ctx)
    assert finding.step == "messages"
    assert finding.line == 3
    assert finding.message =~ sha
    refute finding.message =~ @russian
    assert git!(ctx.root, ["rev-parse", "refs/heads/main"]) == base
    assert git!(ctx.wt, ["symbolic-ref", "--short", "HEAD"]) == "loop/c/x"
  end

  @tag scenario: "verification/FR-1426/S3"
  test "a fixup commit and a merge commit inside the branch are judged", ctx do
    first = commit(ctx.wt, "c.txt", "c: task 1.1")
    git!(ctx.wt, ["switch", "-q", "-c", "side"])
    commit(ctx.wt, "s.txt", "Side work")
    git!(ctx.wt, ["switch", "-q", "loop/c/x"])
    commit(ctx.wt, "d.txt", "More work")
    git!(ctx.wt, ["merge", "-q", "--no-ff", "-m", "Merge side " <> @russian, "side"])
    merge = git!(ctx.wt, ["rev-parse", "HEAD"])
    fix = commit(ctx.wt, "e.txt", "fixup! c: task 1.1 " <> @russian)

    assert {:error, :gate, findings} = land(ctx)

    shas =
      for sha <- [first, merge, fix], Enum.any?(findings, fn f -> f.message =~ sha end), do: sha

    assert Enum.sort(shas) == Enum.sort([merge, fix])
  end

  @tag scenario: "verification/FR-1426/S4"
  test "a Russian merge subject is refused before anything is merged", ctx do
    commit(ctx.wt, "c.txt", "c: task 1.1")
    base = git!(ctx.root, ["rev-parse", "refs/heads/main"])

    assert {:error, :gate, [finding]} = land(ctx, subject: "Land " <> @russian)
    assert finding.step == "messages"
    assert git!(ctx.root, ["rev-parse", "refs/heads/main"]) == base
  end

  defp git!(dir, args), do: Lagrange.Loop.Case.git!(dir, args, Git.runner_env())
end
