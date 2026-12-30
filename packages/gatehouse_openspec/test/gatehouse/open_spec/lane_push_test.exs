defmodule Gatehouse.OpenSpec.LanePushTest do
  # protects: a lane's push is one gated push of HEAD to its own branch on server (coding-loop/FR-495)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.LanePush
  alias Gatehouse.Verdicts

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    server = Path.join(dir, "server.git")
    origin = Path.join(dir, "origin.git")
    main = Path.join(dir, "repo")
    File.mkdir_p!(main)
    git(dir, ["init", "-q", "--bare", "-b", "main", server])
    git(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git_init(main)
    git(main, ["remote", "add", "server", server])
    git(main, ["remote", "add", "origin", origin])
    put(main, "README", "x")
    commit(main, "init")
    git(main, ["push", "-q", "server", "main"])

    lane = Path.join(dir, "lanes/x")
    git(main, ["worktree", "add", "-q", "-b", "lane/x", lane])
    put(lane, "x.txt", "x")
    commit(lane, "add x")

    {:ok, main: main, lane: lane, server: server, origin: origin, shim: shim(dir)}
  end

  @tag scenario: "coding-loop/FR-495/S1"
  test "only a lane branch is pushed", ctx do
    green(ctx.main)
    detached = Path.join(ctx.tmp_dir, "lanes/detached")
    git(ctx.main, ["worktree", "add", "-q", "--detach", detached])
    git(ctx.main, ["checkout", "-q", "-b", "feature/x"])
    green(ctx.main)
    green(detached)

    for dir <- [ctx.main, detached] do
      assert {:error, message} = LanePush.push(dir, git: ctx.shim.bin)
      assert message =~ "lane/"
      assert message =~ "mix gatehouse.lane.new"
    end

    git(ctx.main, ["checkout", "-q", "main"])
    green(ctx.main)
    assert {:error, message} = LanePush.push(ctx.main, git: ctx.shim.bin)
    assert message =~ "lane/"
    refute pushes(ctx.shim) != []
  end

  @tag scenario: "coding-loop/FR-495/S2"
  test "uncommitted work is refused with its paths", ctx do
    green(ctx.lane)
    put(ctx.lane, "x.txt", "changed")
    put(ctx.lane, "lib/new.ex", "defmodule New, do: nil\n")

    assert {:error, message} = LanePush.push(ctx.lane, git: ctx.shim.bin)
    assert message =~ "x.txt"
    assert message =~ "lib/new.ex"
    assert pushes(ctx.shim) == []
  end

  @tag scenario: "coding-loop/FR-495/S3"
  test "the precommit verdict must be green for this tree", ctx do
    assert {:error, none} = LanePush.push(ctx.lane, git: ctx.shim.bin)
    assert none =~ "mix precommit"

    Verdicts.record(ctx.lane, %{
      tree: tree(ctx.lane),
      gate: "precommit",
      status: "failed",
      failed: [%{"step" => "format", "finding" => "lib/a.ex is not formatted"}]
    })

    assert {:error, failed} = LanePush.push(ctx.lane, git: ctx.shim.bin)
    assert failed =~ "mix precommit"
    assert failed =~ "lib/a.ex is not formatted"

    green(ctx.lane)
    put(ctx.lane, "y.txt", "y")
    commit(ctx.lane, "add y")
    assert {:error, other_tree} = LanePush.push(ctx.lane, git: ctx.shim.bin)
    assert other_tree =~ "mix precommit"

    green(ctx.lane, "handback")
    assert {:error, _} = LanePush.push(ctx.lane, git: ctx.shim.bin)
    assert pushes(ctx.shim) == []
  end

  @tag scenario: "coding-loop/FR-495/S4"
  test "one fixed push of HEAD to the lane branch on server", ctx do
    green(ctx.lane)
    head = rev(ctx.lane)

    assert {:ok, _block} = LanePush.push(ctx.lane, git: ctx.shim.bin)
    assert pushes(ctx.shim) == ["push server HEAD:refs/heads/lane/x"]
    assert rev(ctx.server, "refs/heads/lane/x") == head
    assert git_out(ctx.origin, ["for-each-ref"]) == ""

    for flag <- [["--force"], ["--remote", "origin"], ["--branch", "main"]] do
      assert_raise OptionParser.ParseError, fn ->
        Mix.Tasks.Gatehouse.Lane.Push.run(flag ++ [ctx.lane])
      end
    end
  end

  @tag scenario: "coding-loop/FR-495/S5"
  test "a branch that moved on server is refused, never forced or rebased", ctx do
    other = Path.join(ctx.tmp_dir, "other")
    git(ctx.tmp_dir, ["clone", "-q", ctx.server, other])
    git_init(other)
    git(other, ["checkout", "-q", "-b", "lane/x"])
    put(other, "other.txt", "o")
    commit(other, "elsewhere")
    git(other, ["push", "-q", "origin", "lane/x"])
    moved = rev(ctx.server, "refs/heads/lane/x")
    green(ctx.lane)

    assert {:error, message} = LanePush.push(ctx.lane, git: ctx.shim.bin)
    assert message =~ moved
    assert rev(ctx.server, "refs/heads/lane/x") == moved

    calls = File.read!(ctx.shim.log)
    refute calls =~ ~r/\b(rebase|merge)\b/
    refute calls =~ "--force"
  end

  @tag scenario: "coding-loop/FR-495/S6"
  test "the block is the lane report and a second run pushes nothing", ctx do
    put(
      ctx.lane,
      "openspec/changes/widget/tasks.md",
      "## 1. Widgets\n\n- [ ] 1.1 Add it. Verify S1.\n"
    )

    commit(ctx.lane, "plan")

    put(ctx.lane, "openspec/changes/widget/tasks.md", """
    ## 1. Widgets

    - [x] 1.1 Add it. Verify S1.
      Fault-injection: `lib/b.ex` -- B returns nil.
      Caught-by: `test/b_test.exs`.
    """)

    put(ctx.lane, "lib/b.ex", "defmodule B, do: nil\n")
    commit(ctx.lane, "tick")
    green(ctx.lane)
    head = rev(ctx.lane)

    assert {:ok, first} = LanePush.push(ctx.lane, git: ctx.shim.bin)
    assert first =~ "Lines: lib +1 -0, test +0 -0, ticked tasks 1, 1 lib lines per task"
    assert first =~ "Live check: missing: for a fix, mix gatehouse.lane.note live-check"
    {:ok, _} = Gatehouse.LaneReport.note(ctx.lane, "live-check", "mix x.status -> held 0")
    assert {:ok, second} = LanePush.push(ctx.lane, git: ctx.shim.bin)
    assert second =~ "Live check: mix x.status -> held 0\n"
    refute second =~ "live-check: mix x.status"
    assert length(pushes(ctx.shim)) == 1

    for block <- [first, second] do
      assert block =~ "Head: #{head} on lane/x"
      assert block =~ "1.1"
      assert block =~ "Caught-by: `test/b_test.exs`"
      assert block =~ "Pushed: server lane/x"
    end
  end

  @tag scenario: "gates/FR-083/S1"
  test "gates/FR-083/S1 a lane with no cheap verdict is not pushed", ctx do
    Verdicts.record(ctx.lane, %{tree: tree(ctx.lane), gate: "precommit", status: "ok"})

    assert {:error, message} = LanePush.push(ctx.lane, git: ctx.shim.bin)
    assert message =~ "mix gatehouse.handback --cheap"

    cheap(ctx.lane, "failed")
    assert {:error, message} = LanePush.push(ctx.lane, git: ctx.shim.bin)
    assert message =~ "mix gatehouse.handback --cheap"
    assert pushes(ctx.shim) == []
  end

  @tag scenario: "gates/FR-083/S2"
  test "gates/FR-083/S2 a base that moved makes the cheap verdict stale", ctx do
    green(ctx.lane)
    before = rev(ctx.main)
    put(ctx.main, "README", "moved")
    commit(ctx.main, "another landing")
    git(ctx.main, ["push", "-q", "server", "main"])
    git(ctx.main, ["update-ref", "refs/remotes/server/main", before])

    assert {:error, message} = LanePush.push(ctx.lane, git: ctx.shim.bin)
    assert message =~ before
    assert message =~ rev(ctx.main)
    assert pushes(ctx.shim) == []
  end

  @tag scenario: "gates/FR-083/S3"
  test "gates/FR-083/S3 a lane green on the current base is pushed", ctx do
    green(ctx.lane)
    assert {:ok, _block} = LanePush.push(ctx.lane, git: ctx.shim.bin)
    assert rev(ctx.server, "refs/heads/lane/x") == rev(ctx.lane)
  end

  test "a remote that does not give its base stops the push", ctx do
    green(ctx.lane)
    git(ctx.server, ["update-ref", "-d", "refs/heads/main"])
    assert {:error, message} = LanePush.push(ctx.lane, git: ctx.shim.bin)
    assert message =~ "fix: git fetch server main"
    assert pushes(ctx.shim) == []
  end

  defp green(dir, gate \\ "precommit") do
    Verdicts.record(dir, %{tree: tree(dir), gate: gate, status: "ok"})
    cheap(dir, "ok")
  end

  defp cheap(dir, status) do
    Verdicts.record(dir, %{
      tree: tree(dir),
      gate: "handback-cheap",
      status: status,
      commit: rev(dir),
      base: git_out(dir, ["rev-parse", "refs/remotes/server/main"])
    })
  end

  defp tree(dir), do: git_out(dir, ["rev-parse", "HEAD^{tree}"])
  defp rev(dir, ref \\ "HEAD"), do: git_out(dir, ["rev-parse", ref])

  defp pushes(shim) do
    shim.log
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.filter(&String.starts_with?(&1, "push "))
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

  # A bare repository is named by --git-dir, as git -C refuses one under
  # safe.bareRepository=explicit.
  defp git_out(root, args) do
    dir = if String.ends_with?(root, ".git"), do: ["--git-dir=" <> root], else: ["-C", root]
    {out, 0} = System.cmd("git", dir ++ args, stderr_to_stdout: true)
    String.trim(out)
  end
end
