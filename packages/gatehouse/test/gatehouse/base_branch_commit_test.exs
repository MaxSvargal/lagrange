# protects: verification/FR-1003 - the pre-commit hook refuses a commit on the
# base branch, except a land merge and the person's commit.
defmodule Gatehouse.BaseBranchCommitTest do
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture, only: [git!: 2, put!: 3]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @repo Path.expand("../../../..", __DIR__)
  @priv Path.expand("../../priv", __DIR__)
  @author ["-c", "user.name=t", "-c", "user.email=t@t"]

  defp fixture(root, base \\ "main") do
    File.mkdir_p!(root)
    git!(root, ["init", "-q", "-b", base])

    put!(root, ".githooks/pre-commit", File.read!(Path.join(@repo, ".githooks/pre-commit")))
    File.chmod!(Path.join(root, ".githooks/pre-commit"), 0o755)

    for script <- ~w(fix-line pre-commit) do
      rel = "packages/gatehouse/priv/githooks/#{script}"
      put!(root, rel, File.read!(Path.join([@priv, "githooks", script])))
      File.chmod!(Path.join(root, rel), 0o755)
    end

    put!(
      root,
      "packages/gatehouse/priv/refusal_fixes.tsv",
      File.read!(Path.join(@priv, "refusal_fixes.tsv"))
    )

    put!(root, ".gatehouse.exs", inspect(base: base))
    git!(root, ["config", "core.hooksPath", ".githooks"])
    git!(root, ["add", "-A"])
    git!(root, @author ++ ["commit", "-q", "--no-verify", "-m", "Base"])
    root
  end

  defp commit(root, actor, message \\ "Change") do
    put!(root, "file-#{System.unique_integer([:positive])}.txt", message)
    git!(root, ["add", "-A"])

    System.cmd("git", @author ++ ["commit", "-q", "-m", message],
      cd: root,
      env: [{"GATEHOUSE_ACTOR", actor}],
      stderr_to_stdout: true
    )
  end

  @tag subject: "verification/FR-1003/S9"
  test "an agent or orchestrator commit on the base branch is refused", %{tmp_dir: root} do
    fixture(root)

    for actor <- ["agent", "orchestrator"] do
      assert {out, status} = commit(root, actor)
      assert status != 0
      assert out =~ "main"
      assert out =~ "base branch"
      assert out =~ "mix gatehouse.lane.new"
    end
  end

  @tag subject: "verification/FR-1003/S9"
  test "the configured base branch is the one refused", %{tmp_dir: root} do
    fixture(root, "develop")

    assert {out, status} = commit(root, "agent")
    assert status != 0
    assert out =~ "develop"

    git!(root, ["switch", "-q", "-c", "lane/one"])
    assert {_, 0} = commit(root, "agent")
  end

  @tag subject: "verification/FR-1003/S10"
  test "a land merge and a person's commit pass", %{tmp_dir: root} do
    fixture(root)
    git!(root, ["switch", "-q", "-c", "lane/one"])
    assert {_, 0} = commit(root, "agent")
    git!(root, ["switch", "-q", "main"])
    assert {_, 0} = commit(root, "person")
    git!(root, @author ++ ["merge", "--no-ff", "--no-commit", "lane/one"])
    assert {_, 0} = commit(root, "orchestrator", "Merge lane/one")
  end
end
