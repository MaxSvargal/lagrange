defmodule Gatehouse.OpenSpec.LaneDoneTest do
  # protects: a landed lane's worktree and branch are removed, an unmerged one never (coding-loop/FR-257)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.LaneDone

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    origin = Path.join(dir, "origin.git")
    main = Path.join(dir, "repo")
    File.mkdir_p!(main)
    git(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git_init(main)
    git(main, ["remote", "add", "origin", origin])
    put(main, "README", "x")
    commit(main, "init")
    git(main, ["push", "-q", "origin", "main"])

    for name <- ["one", "two"] do
      wt = Path.join(dir, "repo-wt/" <> name)
      git(main, ["worktree", "add", "-q", "-b", "lane/" <> name, wt, "main"])
      put(wt, name <> ".txt", name)
      commit(wt, "add " <> name)
    end

    git(main, ["merge", "-q", "--no-edit", "lane/one"])
    git(main, ["push", "-q", "origin", "main"])
    git(main, ["fetch", "-q", "origin"])

    {:ok, main: main, lanes: Path.join(dir, "repo-wt"), tmp_dir: dir}
  end

  @tag scenario: "coding-loop/FR-257/S1"
  test "a lane merged into origin/main loses its worktree and branch", ctx do
    assert {:ok, path} = LaneDone.remove(ctx.main, "one")
    assert path == Path.join(ctx.lanes, "one")
    refute File.exists?(path)
    refute branch?(ctx.main, "lane/one")
    assert branch?(ctx.main, "lane/two")
  end

  @tag scenario: "coding-loop/FR-257/S2"
  test "an unmerged lane is refused with its commits and nothing is removed", ctx do
    assert {:error, message} = LaneDone.remove(ctx.main, "two")
    assert message =~ "lane/two has commits origin/main lacks"
    assert message =~ "add two"
    assert message =~ "nothing removed"
    assert File.read!(Path.join(ctx.lanes, "two/two.txt")) == "two"
    assert branch?(ctx.main, "lane/two")
  end

  @tag scenario: "coding-loop/FR-257/S3"
  test "a landed lane with an untracked file is kept, the file named, and git never forced",
       ctx do
    wt = Path.join(ctx.lanes, "one")
    put(wt, "lib/new.ex", "defmodule New, do: nil\n")
    shim = shim(ctx.tmp_dir)
    files = listing(wt)
    sha = sha(ctx.main, "lane/one")

    assert {:error, message} = LaneDone.done(ctx.main, "one", git: shim.bin)
    assert message =~ "lib/new.ex"
    assert message =~ "nothing removed"
    assert File.read!(Path.join(wt, "lib/new.ex")) == "defmodule New, do: nil\n"
    assert listing(wt) == files
    assert sha(ctx.main, "lane/one") == sha

    calls = File.read!(shim.log)
    assert calls =~ "status"
    refute calls =~ "--force"
  end

  @tag scenario: "coding-loop/FR-257/S4"
  test "a clean landed lane is removed by its path outside the lanes directory", ctx do
    path = Path.join(ctx.tmp_dir, "elsewhere/three")
    git(ctx.main, ["worktree", "add", "-q", "-b", "lane/three", path, "main"])
    shim = shim(ctx.tmp_dir)

    assert {:ok, message} = LaneDone.done(ctx.main, path, git: shim.bin)
    assert message =~ path
    refute File.exists?(path)
    refute branch?(ctx.main, "lane/three")
    assert branch?(ctx.main, "lane/two")
    refute File.read!(shim.log) =~ "--force"
  end

  @tag scenario: "coding-loop/FR-257/S5"
  test "a lane with neither worktree nor branch is already removed", ctx do
    worktrees = git_out(ctx.main, ["worktree", "list", "--porcelain"])

    assert {:ok, message} = LaneDone.done(ctx.main, "ghost")
    assert message =~ "already removed"
    assert message =~ "lane/ghost"
    assert git_out(ctx.main, ["worktree", "list", "--porcelain"]) == worktrees
  end

  # A `git` that appends each argument list to a log, then runs the real one.
  defp shim(dir) do
    bin = Path.join(dir, "shim/git")
    log = Path.join(dir, "shim/calls.log")
    File.mkdir_p!(Path.dirname(bin))
    File.write!(log, "")

    File.write!(bin, """
    #!/bin/sh
    printf '%s\\n' "$*" >> '#{log}'
    exec '#{System.find_executable("git")}' "$@"
    """)

    File.chmod!(bin, 0o755)
    %{bin: bin, log: log}
  end

  defp listing(dir) do
    for path <- Path.wildcard(Path.join(dir, "**/*"), match_dot: true),
        not String.contains?(path, "/.git"),
        do: Path.relative_to(path, dir)
  end

  defp sha(root, branch), do: git_out(root, ["rev-parse", "refs/heads/" <> branch])

  defp git_out(root, args) do
    {out, 0} = System.cmd("git", ["-C", root | args], stderr_to_stdout: true)
    String.trim(out)
  end

  defp branch?(root, branch) do
    match?(
      {_, 0},
      System.cmd("git", ["-C", root, "show-ref", "--verify", "--quiet", "refs/heads/" <> branch])
    )
  end
end
