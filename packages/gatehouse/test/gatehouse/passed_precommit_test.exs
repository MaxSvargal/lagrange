# protects: testing/FR-9158 - `mix gatehouse.passed precommit` passes on the landing's green precommit, never waits for a prepush.
defmodule Gatehouse.PassedPrecommitTest do
  @moduledoc "The trunk pre-push gate is the green precommit of the pushed tree (`testing/FR-9158`, `testing/FR-1191`)."
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture, only: [git!: 2, put!: 3, repo!: 2, commit!: 2]

  alias Gatehouse.{Gates, Verdicts}
  alias Mix.Tasks.Gatehouse.Passed

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: repo} do
    repo!(repo, %{".gatehouse.exs" => "[]\n", ".gitignore" => "_build/\n", "a.txt" => "a\n"})
    put!(repo, "a.txt", "landed\n")
    commit!(repo, "landed")
    head = repo |> git!(["rev-parse", "HEAD"]) |> String.trim()
    tree = repo |> git!(["rev-parse", "HEAD^{tree}"]) |> String.trim()
    %{repo: repo, head: head, tree: tree}
  end

  defp in_root(dir, fun) do
    Gatehouse.Config.put_scoped(:root, dir)
    fun.()
  end

  # The task's exit reason, or `nil` when it returns.
  defp passed(repo, gate, commit) do
    in_root(repo, fn ->
      try do
        Passed.run([gate, commit])
        nil
      catch
        :exit, reason -> reason
      end
    end)
  end

  @tag scenario: "testing/FR-9158/S1"
  test "a green precommit verdict on the pushed tree passes, a red one or none refuses", ctx do
    assert passed(ctx.repo, "precommit", ctx.head) == {:shutdown, 1}
    assert_received {:mix_shell, :error, [refused]}
    assert refused =~ "precommit has no recorded pass on #{ctx.head}"

    :ok = Verdicts.record(ctx.repo, %{tree: ctx.tree, gate: "precommit", status: "ok"})
    assert passed(ctx.repo, "precommit", ctx.head) == nil
    assert_received {:mix_shell, :info, ["precommit: passed on " <> how]}
    assert how =~ "green verdict"

    :ok = Verdicts.record(ctx.repo, %{tree: ctx.tree, gate: "precommit", status: "failed"})
    assert passed(ctx.repo, "precommit", ctx.head) == {:shutdown, 1}
  end

  @tag scenario: "testing/FR-9158/S2"
  test "a verdict of another tree does not stand for the pushed one", ctx do
    put!(ctx.repo, "a.txt", "another\n")
    tree = Gates.tree_hash(ctx.repo)
    :ok = Verdicts.record(ctx.repo, %{tree: tree, gate: "precommit", status: "ok"})
    put!(ctx.repo, "a.txt", "landed\n")

    assert passed(ctx.repo, "precommit", ctx.head) == {:shutdown, 1}
  end

  @tag scenario: "testing/FR-9158/S3"
  test "a recorded prepush pass of the commit also passes, and the prepush gate reads only its own",
       ctx do
    :ok = Verdicts.record(ctx.repo, %{tree: ctx.tree, gate: "precommit", status: "ok"})
    assert passed(ctx.repo, "prepush", ctx.head) == {:shutdown, 1}
    File.rm!(Verdicts.path(ctx.repo))

    assert Gates.record_commit(:prepush, ctx.head, ctx.repo) == :recorded
    assert passed(ctx.repo, "precommit", ctx.head) == nil
    File.rm!(Gates.ledger(:prepush, ctx.repo))
    assert passed(ctx.repo, "prepush", ctx.head) == nil
  end

  @tag scenario: "testing/FR-1191/S2"
  test "the precommit record step records the working tree, dirty or not, for its commit", ctx do
    put!(ctx.repo, "a.txt", "next\n")
    in_root(ctx.repo, fn -> Mix.Tasks.Gatehouse.Passed.Record.run(["precommit"]) end)
    assert_received {:mix_shell, :info, ["precommit: pass recorded on tree " <> _]}

    commit!(ctx.repo, "next")
    next = ctx.repo |> git!(["rev-parse", "HEAD"]) |> String.trim()

    assert passed(ctx.repo, "precommit", next) == nil
    assert passed(ctx.repo, "precommit", ctx.head) == {:shutdown, 1}
  end

  # A `mix` that appends its argv to `calls` and exits `status`.
  defp mix!(repo, status) do
    dir = Path.join(Path.dirname(repo), "bin-#{Path.basename(repo)}")
    calls = Path.join(dir, "calls")
    File.rm(calls)
    put!(dir, "mix", "#!/bin/sh\necho \"$*\" >> '#{calls}'\nexit #{status}\n")
    File.chmod!(Path.join(dir, "mix"), 0o755)
    Gatehouse.Config.put_scoped(:mix, Path.join(dir, "mix"))
    calls
  end

  defp calls(path), do: if(File.exists?(path), do: File.read!(path), else: "")

  defp head!(repo), do: repo |> git!(["rev-parse", "HEAD"]) |> String.trim()

  @tag scenario: "testing/FR-9182/S1"
  test "a commit whose tree is a passed tree passes and runs nothing", ctx do
    calls = mix!(ctx.repo, 1)
    in_root(ctx.repo, fn -> Mix.Tasks.Gatehouse.Passed.Record.run(["precommit"]) end)
    git!(ctx.repo, ["commit", "-q", "--allow-empty", "-m", "reworded"])

    assert passed(ctx.repo, "precommit", head!(ctx.repo)) == nil
    assert calls(calls) == ""
  end

  @tag scenario: "testing/FR-9182/S2"
  test "only paths no compile or test reads changed since a passed ancestor: its pass stands",
       ctx do
    calls = mix!(ctx.repo, 1)
    :ok = Verdicts.record(ctx.repo, %{tree: ctx.tree, gate: "precommit", status: "ok"})
    put!(ctx.repo, "openspec/changes/c/contract.yaml", "status: approved\n")
    commit!(ctx.repo, "approve")
    put!(ctx.repo, "docs/a.md", "doc\n")
    put!(ctx.repo, "packages/p/README.md", "readme\n")
    commit!(ctx.repo, "docs")

    assert passed(ctx.repo, "precommit", head!(ctx.repo)) == nil
    assert_received {:mix_shell, :info, ["precommit: passed on " <> how]}
    assert how =~ "the pass of #{String.slice(ctx.head, 0, 12)} stands: 3 paths"
    assert calls(calls) == ""
  end

  @tag scenario: "testing/FR-9182/S3"
  test "code changed since a passed ancestor runs only the steps changed since it", ctx do
    calls = mix!(ctx.repo, 0)
    :ok = Verdicts.record(ctx.repo, %{tree: ctx.tree, gate: "precommit", status: "ok"})
    put!(ctx.repo, "priv/gettext/en/LC_MESSAGES/x.md", "x\n")
    commit!(ctx.repo, "gettext")

    assert passed(ctx.repo, "precommit", head!(ctx.repo)) == nil
    assert calls(calls) == "gatehouse.run precommit --since #{ctx.head}\n"

    calls = mix!(ctx.repo, 1)
    put!(ctx.repo, "a.txt", "code\n")
    commit!(ctx.repo, "code")

    assert passed(ctx.repo, "precommit", head!(ctx.repo)) == {:shutdown, 1}
    assert calls(calls) == "gatehouse.run precommit --since #{ctx.head}\n"
  end

  @tag scenario: "testing/FR-9182/S3"
  test "a commit the checkout is not at is refused with the command, running nothing", ctx do
    calls = mix!(ctx.repo, 0)
    :ok = Verdicts.record(ctx.repo, %{tree: ctx.tree, gate: "precommit", status: "ok"})
    put!(ctx.repo, "a.txt", "code\n")
    commit!(ctx.repo, "code")
    pushed = head!(ctx.repo)
    put!(ctx.repo, "a.txt", "dirty\n")

    assert passed(ctx.repo, "precommit", pushed) == {:shutdown, 1}
    assert_received {:mix_shell, :error, [refused]}
    assert refused =~ "mix gatehouse.run precommit --since #{ctx.head}"
    assert calls(calls) == ""
  end

  @tag scenario: "testing/FR-9182/S3"
  test "with no passed ancestor the push is refused and no gate runs", ctx do
    calls = mix!(ctx.repo, 0)
    put!(ctx.repo, "a.txt", "code\n")
    commit!(ctx.repo, "code")

    assert passed(ctx.repo, "precommit", head!(ctx.repo)) == {:shutdown, 1}
    assert calls(calls) == ""
  end
end
