defmodule Ops.LaneTableTest do
  @moduledoc """
  `coding-loop/FR-258`: one row per lane worktree with its branch, distance
  from the local `origin/main`, age, uncommitted files and changes.
  """
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-258

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    origin = Path.join(dir, "origin.git")
    main = Path.join(dir, "repo")
    git(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git(dir, ["clone", "-q", origin, main])
    put(main, "README", "x")
    commit(main, "init")
    git(main, ["push", "-q", "origin", "main"])

    one = Path.join(dir, "repo-wt/one")
    git(main, ["worktree", "add", "-q", "-b", "lane/one", one, "main"])
    put(one, "openspec/changes/do-one/.openspec.yaml", "schema: lagrange\nstatus: draft\n")
    commit(one, "plan one")
    put(one, "a.txt", "a")
    put(one, "openspec/changes/do-two/.openspec.yaml", "status: approved\n")

    git(main, ["worktree", "add", "-q", "-b", "lane/done", Path.join(dir, "repo-wt/done"), "main"])

    git(main, ["worktree", "add", "-q", "-b", "elsewhere", Path.join(dir, "other/x"), "main"])

    {:ok, main: main}
  end

  @tag scenario: "coding-loop/FR-258/S1"
  test "each lane worktree is one row; trees outside the lanes root are not", ctx do
    now = String.to_integer(String.trim(git(ctx.main, ["log", "-1", "--format=%ct"])))

    rows = Ops.LaneTable.rows(ctx.main, now + 7500)

    assert [done, one] = Enum.sort_by(rows, & &1.lane)

    assert %{branch: "lane/one", ahead: 1, merged: false, dirty: 2} = one
    assert one.changes == [{"do-one", "draft"}, {"do-two", "approved"}]
    assert %{branch: "lane/done", ahead: 0, merged: true, dirty: 0, changes: []} = done

    table = Ops.LaneTable.format(rows)
    assert table =~ ~r/^lane\s+branch\s+ahead\s+merged\s+age\s+dirty\s+changes$/m

    assert table =~
             ~r/^one\s+lane\/one\s+1\s+no\s+2h\s+2\s+do-one \(draft\), do-two \(approved\)$/m

    assert table =~ ~r/^done\s+lane\/done\s+0\s+yes\s+2h\s+0\s+-$/m
    refute table =~ "elsewhere"
  end

  defp put(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp commit(root, message) do
    git(root, ["add", "-A"])
    git(root, ["commit", "-q", "-m", message])
  end

  defp git(dir, args) do
    env = [
      {"GIT_AUTHOR_NAME", "t"},
      {"GIT_AUTHOR_EMAIL", "t@example.com"},
      {"GIT_COMMITTER_NAME", "t"},
      {"GIT_COMMITTER_EMAIL", "t@example.com"},
      {"GIT_CONFIG_GLOBAL", "/dev/null"}
    ]

    {out, 0} = System.cmd("git", ["-C", dir | args], env: env, stderr_to_stdout: true)
    out
  end
end
