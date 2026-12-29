# protects: testing/FR-1403 a push to main runs the id and status checks over the pushed commit's own openspec tree after the recorded pass is read, and refuses any finding whatever pass is recorded or imported
defmodule Gatehouse.OpenSpec.PrePushTreeCheckTest do
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.TreeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Fixed at compile time: the working directory is global and other async tests change it.
  @hooks Path.expand("../../../../gatehouse/priv/githooks", __DIR__)

  setup %{tmp_dir: dir} do
    repo = Path.join(dir, "repo")
    remote = Path.join(dir, "remote.git")
    File.mkdir_p!(repo)
    {_, 0} = System.cmd("git", ["init", "-q", "--bare", "-b", "main", remote])
    TreeFixture.git_init(repo)
    TreeFixture.git(repo, ["remote", "add", "origin", remote])
    TreeFixture.git(repo, ["config", "core.hooksPath", @hooks])
    TreeFixture.put(repo, ".gitignore", "_build/\n")
    TreeFixture.config(repo, [])
    TreeFixture.put(repo, "openspec/specs/x/spec.md", "# x\n")
    TreeFixture.change(repo, "base")
    TreeFixture.commit(repo, "base")
    base = head(repo)
    record(repo, base, :local)
    assert {_, 0} = push(dir, repo)
    %{repo: repo, remote: remote, base: base}
  end

  defp head(repo) do
    {sha, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: repo)
    String.trim(sha)
  end

  defp remote_main(remote) do
    {sha, 0} = System.cmd("git", ["rev-parse", "main"], cd: remote)
    String.trim(sha)
  end

  defp record(repo, sha, :local),
    do: :recorded = Gatehouse.Gates.record_commit(:prepush, sha, repo)

  defp record(repo, sha, :imported) do
    {tree, 0} = System.cmd("git", ["rev-parse", sha <> "^{tree}"], cd: repo)
    ledger = Gatehouse.Gates.ledger(:prepush, repo)
    File.mkdir_p!(Path.dirname(ledger))
    File.write!(ledger, "prepush\t#{sha}\t#{String.trim(tree)}\tfrom:dev1@loop\n", [:append])
  end

  # A `mix` on PATH that runs the named task from this suite's build, so the real hook calls real tasks.
  defp shim(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    script = Path.join(bin, "task.exs")

    File.write!(script, """
    Mix.start()
    Mix.shell(Mix.Shell.IO)
    [task | args] = System.argv()
    Mix.Task.run(task, args)
    """)

    pa =
      :code.get_path()
      |> Enum.map(&to_string/1)
      |> Enum.filter(&String.contains?(&1, "_build"))
      |> Enum.map_join(" ", &"-pa '#{&1}'")

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    exec elixir #{pa} #{script} "$@"
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    bin
  end

  defp push(dir, repo) do
    System.cmd("git", ["push", "-q", "origin", "HEAD:refs/heads/main"],
      cd: repo,
      env: [{"PATH", shim(dir) <> ":" <> System.get_env("PATH")}],
      stderr_to_stdout: true
    )
  end

  defp added(id),
    do: "## ADDED Requirements\n\n### Requirement: `#{id}` - one\n\nIt SHALL hold.\n"

  defp collide(repo) do
    TreeFixture.change(repo, "first", %{"specs/x/spec.md" => added("fixture-x/FR-1")})
    TreeFixture.change(repo, "second", %{"specs/x/spec.md" => added("fixture-x/FR-1")})
  end

  @tag scenario: "testing/FR-1403/S1"
  test "a collision on the pushed tree is refused", %{tmp_dir: dir} = ctx do
    collide(ctx.repo)
    TreeFixture.commit(ctx.repo, "collide")
    record(ctx.repo, head(ctx.repo), :local)

    assert {out, code} = push(dir, ctx.repo)
    assert code != 0, out
    assert out =~ "fixture-x/FR-1  claimed by first, second", out
    assert remote_main(ctx.remote) == ctx.base
  end

  @tag scenario: "testing/FR-1403/S2"
  test "a draft with a ticked task is refused and no file changes", %{tmp_dir: dir} = ctx do
    TreeFixture.change(ctx.repo, "d", %{"tasks.md" => "## 1. Work\n\n- [x] 1.1 Did it\n"})
    TreeFixture.commit(ctx.repo, "ticked draft")
    record(ctx.repo, head(ctx.repo), :local)

    assert {out, code} = push(dir, ctx.repo)
    assert code != 0, out
    assert out =~ "openspec/changes/d/.openspec.yaml  `draft`, with work already ticked", out
    assert remote_main(ctx.remote) == ctx.base
    assert {"", 0} = System.cmd("git", ["status", "--porcelain"], cd: ctx.repo)
  end

  # guards: verification/FR-10637
  @tag scenario: "verification/FR-10637/S1"
  test "the scope base is the newer of the ref and its upstream", %{tmp_dir: dir} = ctx do
    git = &TreeFixture.git(ctx.repo, &1)
    git.(["fetch", "-q", "origin"])
    git.(["branch", "-q", "--set-upstream-to=origin/main", "main"])
    TreeFixture.change(ctx.repo, "old", %{"tasks.md" => "## 1. Work\n\n- [x] 1.1 Did it\n"})
    TreeFixture.commit(ctx.repo, "a finding on main")
    main = head(ctx.repo)
    git.(["switch", "-q", "-c", "lane"])
    TreeFixture.put(ctx.repo, "notes.md", "n\n")
    TreeFixture.commit(ctx.repo, "clean")
    lane = head(ctx.repo)

    assert {_, 0} = tree_check(dir, ctx.repo, lane)

    git.(["update-ref", "refs/heads/main", ctx.base])
    assert {out, 1} = tree_check(dir, ctx.repo, lane)
    assert out =~ "openspec/changes/old/.openspec.yaml", out

    git.(["update-ref", "refs/remotes/origin/main", main])
    assert {_, 0} = tree_check(dir, ctx.repo, lane)
  end

  defp tree_check(dir, repo, sha) do
    System.cmd(
      Path.join(shim(dir), "mix"),
      ["gatehouse.openspec.tree_check", sha, "--base", "main"],
      cd: repo,
      stderr_to_stdout: true
    )
  end

  @tag scenario: "testing/FR-1403/S3"
  test "the pushed commit is read, not the working tree", %{tmp_dir: dir} = ctx do
    TreeFixture.put(ctx.repo, "notes.md", "n\n")
    TreeFixture.commit(ctx.repo, "clean")
    sha = head(ctx.repo)
    record(ctx.repo, sha, :local)
    collide(ctx.repo)

    assert {out, 0} = push(dir, ctx.repo)
    refute out =~ "claimed by", out
    refute out =~ "findings", out
    assert remote_main(ctx.remote) == sha
  end

  @tag scenario: "testing/FR-1403/S4"
  test "an imported pass does not excuse the tree", %{tmp_dir: dir} = ctx do
    collide(ctx.repo)
    TreeFixture.commit(ctx.repo, "collide")
    record(ctx.repo, head(ctx.repo), :imported)

    assert {out, code} = push(dir, ctx.repo)
    assert code != 0, out
    assert out =~ "fixture-x/FR-1  claimed by first, second", out
    assert remote_main(ctx.remote) == ctx.base
  end

  @tag scenario: "testing/FR-1403/S3"
  test "a deferral is judged by the files of the pushed commit", %{tmp_dir: dir} = ctx do
    tasks = &"## 1. Work\n\n- [ ] 1.1 {later: #{&1} a day after} Record it\n"
    TreeFixture.put(ctx.repo, "docs/notes.md", "n\n")
    TreeFixture.change(ctx.repo, "e", %{"tasks.md" => tasks.("docs/notes.md")})
    TreeFixture.commit(ctx.repo, "defer to a file")
    sha = head(ctx.repo)
    record(ctx.repo, sha, :local)

    assert {out, 0} = push(dir, ctx.repo)
    refute out =~ "findings", out
    assert remote_main(ctx.remote) == sha

    TreeFixture.change(ctx.repo, "f", %{"tasks.md" => tasks.("docs/gone.md")})
    TreeFixture.commit(ctx.repo, "defer to nothing")
    TreeFixture.put(ctx.repo, "docs/gone.md", "only in the working tree\n")
    record(ctx.repo, head(ctx.repo), :local)

    assert {out, code} = push(dir, ctx.repo)
    assert code != 0, out
    assert out =~ "tree_check: 1 findings", out
    assert out =~ "docs/gone.md", out
    assert remote_main(ctx.remote) == sha
  end
end
