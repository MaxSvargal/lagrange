defmodule Gatehouse.PushRecordTest do
  @moduledoc "The push hook reads a recorded pass (`testing/FR-940`)."
  use ExUnit.Case, async: true

  # The root the tasks find, scoped to this test in place of its working directory.
  defp in_root(dir, fun) do
    Gatehouse.Config.put_scoped(:root, dir)
    fun.()
  end

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Gatehouse.Gates

  setup %{tmp_dir: repo} do
    git = &System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | &1], cd: repo)
    File.write!(Path.join(repo, ".gitignore"), "_build/\n")
    File.write!(Path.join(repo, "a.txt"), "a\n")
    for args <- [~w(init -b main -q), ~w(add -A), ~w(commit -q -m a)], do: {_, 0} = git.(args)
    File.write!(Path.join(repo, "a.txt"), "b\n")
    for args <- [~w(add -A), ~w(commit -q -m b)], do: {_, 0} = git.(args)
    {head, 0} = git.(~w(rev-parse HEAD))
    {parent, 0} = git.(~w(rev-parse HEAD~1))
    %{head: String.trim(head), parent: String.trim(parent)}
  end

  @tag subject: "testing/FR-940/S3"
  test "a pass with a tracked file changed records nothing for the commit", %{
    tmp_dir: repo,
    head: head
  } do
    File.write!(Path.join(repo, "a.txt"), "dirty\n")

    assert Gates.record_commit(:prepush, head, repo) == {:dirty, head}
    refute File.exists?(Gates.ledger(:prepush, repo))
    refute Gates.passed?(:prepush, head, repo)
  end

  @tag subject: "Gatehouse.Gates/records-a-clean-pass"
  test "a pass on a clean tree records the commit, and an untracked file does not count", %{
    tmp_dir: repo,
    head: head,
    parent: parent
  } do
    File.write!(Path.join(repo, "notes.md"), "n\n")

    assert Gates.record_commit(:prepush, head, repo) == :recorded
    assert Gates.passed?(:prepush, head, repo)
    assert Gates.passed?(:prepush, "HEAD", repo)
    refute Gates.passed?(:prepush, parent, repo)
    refute Gates.passed?(:precommit, head, repo)
  end

  @tag subject: "Gatehouse.Gates/no-record-when-head-moved"
  test "a run whose HEAD moved under it records nothing", %{
    tmp_dir: repo,
    head: head,
    parent: parent
  } do
    assert Gates.record_commit(:prepush, parent, repo) == {:dirty, parent}
    refute Gates.passed?(:prepush, head, repo)
  end

  @tag subject: "testing/FR-940/S2"
  test "mix gatehouse.passed on a head with no record exits 1 naming mix prepush and the commit",
       %{tmp_dir: repo, head: head, parent: parent} do
    assert Gates.record_commit(:prepush, head, repo) == :recorded
    File.write!(Path.join(repo, ".gatehouse.exs"), "[]\n")
    passed = &in_root(repo, fn -> Mix.Tasks.Gatehouse.Passed.run(["prepush", &1]) end)

    passed.(head)
    assert_received {:mix_shell, :info, ["prepush: passed on " <> ^head]}

    assert catch_exit(passed.(parent)) == {:shutdown, 1}
    assert_received {:mix_shell, :error, [refused]}
    assert refused =~ "mix prepush"
    assert refused =~ parent
  end

  @tag scenario: "testing/FR-1191/S1"
  test "mix gatehouse.passed.record records a clean tree and refuses a dirty one", %{
    tmp_dir: repo,
    head: head
  } do
    File.write!(Path.join(repo, ".gatehouse.exs"), "[]\n")

    record = fn ->
      in_root(repo, fn -> Mix.Tasks.Gatehouse.Passed.Record.run(["prepush"]) end)
    end

    File.write!(Path.join(repo, "a.txt"), "dirty\n")
    assert catch_exit(record.()) == {:shutdown, 1}
    refute File.exists?(Gates.ledger(:prepush, repo))

    File.write!(Path.join(repo, "a.txt"), "b\n")
    record.()
    assert Gates.passed?(:prepush, head, repo)
  end

  # Fixed at compile time: the working directory is global and other async tests change it.
  @hook_path Path.expand("../../priv/githooks/pre-push", __DIR__)

  defp hook(repo, stdin, status) do
    bin = Path.join(repo, "_build/bin")
    File.mkdir_p!(bin)
    calls = Path.join(repo, "_build/mix.calls")
    File.rm(calls)

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    echo "$*" >> #{calls}
    exit #{status}
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    input = Path.join(repo, "_build/stdin")
    File.write!(input, stdin)
    hook = @hook_path

    {_out, exit} =
      System.cmd("sh", ["-c", "sh #{hook} origin url < #{input}"],
        cd: repo,
        env: [{"PATH", bin <> ":" <> System.get_env("PATH")}],
        stderr_to_stdout: true
      )

    {exit, String.split(File.read(calls) |> elem(1), "\n", trim: true)}
  end

  @tag subject: ["testing/FR-940/S1", "testing/FR-940/S2"]
  test "a trunk push reads the precommit record, checks its own tree, and waits on no prepush pass",
       %{
         tmp_dir: repo,
         head: head
       } do
    trunk = "refs/heads/x #{head} refs/heads/main #{String.duplicate("0", 40)}\n"

    assert hook(repo, trunk, 0) ==
             {0, ["gatehouse.passed precommit #{head}", "gatehouse.openspec.tree_check #{head}"]}

    assert {1, ["gatehouse.passed precommit " <> _]} = hook(repo, trunk, 1)

    assert hook(repo, "refs/heads/x #{head} refs/heads/feature #{head}\n", 0) ==
             {0, ["gatehouse.passed openspec.check #{head}"]}

    assert hook(repo, "refs/heads/x #{head} refs/heads/feature #{head}\n", 1) ==
             {1, ["gatehouse.passed openspec.check #{head}", "openspec.check", "openspec.check"]}
  end

  @tag subject: "testing/FR-940/S1"
  test "a push of only .openspec.yaml edits on top of the remote main needs no precommit pass",
       %{tmp_dir: repo, head: head} do
    git = &System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | &1], cd: repo)
    yaml = Path.join(repo, "openspec/changes/c-one/.openspec.yaml")
    File.mkdir_p!(Path.dirname(yaml))
    File.write!(yaml, "status: approved\npriority: 1\n")
    for args <- [~w(add -A), ~w(commit -q -m priority)], do: {_, 0} = git.(args)
    {steer, 0} = git.(~w(rev-parse HEAD))
    steer = String.trim(steer)

    assert hook(repo, "refs/heads/x #{steer} refs/heads/main #{head}\n", 0) ==
             {0, ["gatehouse.openspec.tree_check #{steer}"]}

    assert {1, ["gatehouse.passed precommit " <> _]} =
             hook(repo, "refs/heads/x #{steer} refs/heads/main #{String.duplicate("0", 40)}\n", 1)

    File.write!(Path.join(repo, "a.txt"), "c\n")
    for args <- [~w(add -A), ~w(commit -q -m code)], do: {_, 0} = git.(args)
    {code, 0} = git.(~w(rev-parse HEAD))

    assert {1, ["gatehouse.passed precommit " <> _]} =
             hook(repo, "refs/heads/x #{String.trim(code)} refs/heads/main #{head}\n", 1)
  end

  @tag scenario: "testing/FR-1190/S5"
  test "a range that deletes or renames a package reads the prepush pass, any other the precommit",
       %{tmp_dir: repo} do
    git = &System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | &1], cd: repo)
    rev = fn -> git.(~w(rev-parse HEAD)) |> elem(0) |> String.trim() end

    commit = fn message ->
      for args <- [~w(add -A), ["commit", "-q", "-m", message]], do: {_, 0} = git.(args)
    end

    push = fn from, to -> hook(repo, "refs/heads/x #{to} refs/heads/main #{from}\n", 0) end

    File.mkdir_p!(Path.join(repo, "packages/old/lib"))
    File.write!(Path.join(repo, "packages/old/mix.exs"), "old\n")
    File.write!(Path.join(repo, "packages/old/lib/old.ex"), "old\n")
    commit.("package")
    base = rev.()

    File.write!(Path.join(repo, "packages/old/lib/old.ex"), "changed\n")
    commit.("edit")
    edit = rev.()
    assert {0, ["gatehouse.passed precommit " <> _, _]} = push.(base, edit)

    {_, 0} = git.(~w(mv packages/old packages/new))
    commit.("rename")
    renamed = rev.()
    assert {0, ["gatehouse.passed prepush " <> _, _]} = push.(edit, renamed)

    {_, 0} = git.(~w(rm -r -q packages/new))
    commit.("remove")
    assert {0, ["gatehouse.passed prepush " <> _, _]} = push.(renamed, rev.())
    assert {0, ["gatehouse.passed precommit " <> _, _]} = push.(String.duplicate("0", 40), rev.())
  end
end
