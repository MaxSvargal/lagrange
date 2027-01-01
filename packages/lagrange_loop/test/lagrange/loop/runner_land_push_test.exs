# protects: coding-loop/FR-032 a landed main is pushed to main and green in one atomic leased push
# protects: coding-loop/FR-600 a landing pushes main alone and leaves green to the host's check
# protects: coding-loop/FR-10026 a red main refuses no landing path; only the merged tree's gate does
# protects: coding-loop/FR-10308 a landing records M's precommit pass before its push, and a push
# refused for a missing pass or a land grade the harness failed requeues, never parks
defmodule Lagrange.Loop.RunnerLandPushTest do
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Case, except: [git!: 2]

  alias Lagrange.Loop.{Git, HarnessVerdict, Land}

  setup %{tmp_dir: dir} do
    origin = Path.join(dir, "origin.git")
    root = Path.join(dir, "root")
    git!(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git!(dir, ["clone", "-q", origin, root])
    File.write!(Path.join(root, "a.txt"), "a")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "old"])
    git!(root, ["push", "-q", "origin", "main", "main:green"])
    git!(root, ["switch", "-q", "--detach"])

    wt = Path.join(dir, "wt")
    git!(root, ["worktree", "add", "-q", "-b", "loop/c/x", wt, "main"])
    File.write!(Path.join(wt, "c.txt"), "c")
    git!(wt, ["add", "-A"])
    git!(wt, ["commit", "-q", "-m", "c: task 1.1"])

    {:ok, origin: origin, root: root, wt: wt, dir: dir}
  end

  @tag scenario: "coding-loop/FR-032/S5"
  test "a landed M moves origin's main and green in one push", ctx do
    assert {:ok, m} = Land.land(ctx.root, ctx.wt, "loop/c/x", "main", subject: "c", push: true)

    assert git!(ctx.origin, ["rev-parse", "main"]) == m
    assert git!(ctx.origin, ["rev-parse", "green"]) == m
    assert git!(ctx.root, ["rev-parse", "refs/heads/main"]) == m
  end

  @tag scenario: "coding-loop/FR-032/S5"
  test "a push that moved origin's main after the fetch moves neither; the branch is graded again",
       ctx do
    test = self()
    other = Path.join(ctx.dir, "other")
    git!(ctx.dir, ["clone", "-q", ctx.origin, other])
    old = git!(ctx.origin, ["rev-parse", "main"])

    grade = fn wt ->
      send(test, {:graded, git!(wt, ["rev-parse", "HEAD~1"])})

      if git!(ctx.origin, ["rev-parse", "main"]) == old do
        File.write!(Path.join(other, "o.txt"), "o")
        git!(other, ["add", "-A"])
        git!(other, ["commit", "-q", "-m", "other landing"])
        git!(other, ["push", "-q", "origin", "main"])
      end

      %{passed: true, findings: []}
    end

    assert {:ok, m} =
             Land.land(ctx.root, ctx.wt, "loop/c/x", "main",
               subject: "c",
               grade: grade,
               push: true
             )

    x = git!(other, ["rev-parse", "HEAD"])
    assert_received {:graded, ^old}
    assert_received {:graded, ^x}
    assert git!(ctx.origin, ["rev-parse", "main"]) == m
    assert git!(ctx.origin, ["rev-parse", "green"]) == m
    assert git!(ctx.origin, ["rev-parse", "main^1"]) == x
  end

  @tag scenario: "coding-loop/FR-032/S5"
  test "a base another process fetched during the grade is a moved base; its landing stays",
       ctx do
    test = self()
    other = Path.join(ctx.dir, "other")
    git!(ctx.dir, ["clone", "-q", ctx.origin, other])
    old = git!(ctx.origin, ["rev-parse", "main"])

    grade = fn wt ->
      send(test, {:graded, git!(wt, ["rev-parse", "HEAD~1"])})

      if git!(ctx.origin, ["rev-parse", "main"]) == old do
        File.write!(Path.join(other, "o.txt"), "o")
        git!(other, ["add", "-A"])
        git!(other, ["commit", "-q", "-m", "other landing"])
        git!(other, ["push", "-q", "origin", "main"])
        git!(ctx.root, ["fetch", "-q", "origin"])
      end

      %{passed: true, findings: []}
    end

    assert {:ok, m} =
             Land.land(ctx.root, ctx.wt, "loop/c/x", "main",
               subject: "c",
               grade: grade,
               push: :main
             )

    x = git!(other, ["rev-parse", "HEAD"])
    assert_received {:graded, ^old}
    assert_received {:graded, ^x}
    assert git!(ctx.origin, ["rev-parse", "main"]) == m
    assert git!(ctx.origin, ["rev-parse", "main^1"]) == x
  end

  describe "coding-loop/FR-600" do
    @req "x/FR-#{200 + 1}"
    @spec_text """
    ## ADDED Requirements

    ### Requirement: `#{@req}` - a level

    The app SHALL keep a level.

    #### Scenario: kept {##{@req}/S1}
    - **WHEN** an item is saved
    - **THEN** its level is kept
    """

    @tag scenario: "coding-loop/FR-600/S1"
    test "a prepush landing leaves green to the host's check", %{dir: dir} do
      {root, origin} = loop_world(dir, "prepush")
      green = git!(origin, ["rev-parse", "green"])

      m = land_c(root)

      assert git!(origin, ["log", "-1", "--format=%s", "main"]) == "c"
      assert git!(origin, ["rev-parse", "main"]) == m
      assert git!(origin, ["rev-parse", "green"]) == green
    end

    @tag scenario: "coding-loop/FR-600/S2"
    test "coding-loop/FR-600/S2 a precommit landing leaves green", %{dir: dir} do
      {root, origin} = loop_world(dir, "precommit")
      green = git!(origin, ["rev-parse", "green"])

      m = land_c(root)

      assert git!(origin, ["log", "-1", "--format=%s", "main"]) == "c"
      assert git!(origin, ["rev-parse", "main"]) == m
      assert git!(origin, ["rev-parse", "green"]) == green
    end
  end

  # A loop checkout with `push: true` and `finish_gate`, detached, whose
  # `origin` holds `main` and `green` at the fixture.
  defp loop_world(dir, gate) do
    change =
      planned("status: approved\n", %{
        tasks: tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]),
        spec: @spec_text,
        radius: "coupled"
      })

    config = "[push: true, finish_gate: #{inspect(gate)}]"
    root = repo!(Path.join(dir, "loop"), %{"c" => change}, config: config)
    origin = Path.join(dir, "loop-origin.git")
    git!(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git!(root, ["remote", "add", "origin", origin])
    git!(root, ["push", "-q", "origin", "main", "main:green"])
    git!(root, ["fetch", "-q", "origin"])
    git!(root, ["switch", "-q", "--detach"])
    {root, origin}
  end

  defp land_c(root) do
    {{:ok, :converged, _loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok 1"}}], review: [verdict("pass")])

    git!(root, ["rev-parse", "refs/heads/main"])
  end

  defp red_main!(root) do
    Ash.create!(
      Lagrange.Loop.Store.Hold,
      %{
        repo_root: root,
        repo: "origin",
        target: "landing:origin",
        reason: "main abc of origin is red at test:lagrange_loop",
        by: "lane-7",
        lifts: "a green prove of main"
      },
      action: :place
    )
  end

  @tag scenario: "coding-loop/FR-10026/S1"
  test "a finished change lands while main is red when its merged tree passes", ctx do
    red_main!(ctx.root)
    passed = fn _wt -> %{passed: true, findings: []} end

    assert {:ok, m} =
             Land.queued(ctx.root, ctx.wt, "loop/c/x", "main",
               subject: "c",
               push: true,
               grade: passed
             )

    assert git!(ctx.origin, ["rev-parse", "main"]) == m
    assert git!(ctx.origin, ["rev-parse", "green"]) == m
    assert git!(ctx.root, ["rev-parse", "refs/heads/main"]) == m
  end

  @tag scenario: "coding-loop/FR-10026/S1"
  test "only the merged tree's gate refuses the landing", ctx do
    red_main!(ctx.root)
    old = git!(ctx.root, ["rev-parse", "refs/heads/main"])
    red = fn _wt -> %{passed: false, findings: [%{step: "precommit", file: "c.txt"}]} end

    assert {:error, :gate, _} =
             Land.queued(ctx.root, ctx.wt, "loop/c/x", "main", subject: "c", grade: red)

    assert git!(ctx.root, ["rev-parse", "refs/heads/main"]) == old
    assert git!(ctx.origin, ["rev-parse", "main"]) == old
  end

  @tag scenario: "coding-loop/FR-10026/S2"
  test "a red main starts the queue's lander", ctx do
    red_main!(ctx.root)
    {:ok, _} = Gatehouse.OpenSpec.Land.enqueue(ctx.wt, "loop/c/x", change: "c")
    test = self()

    start = fn ->
      send(test, :started)
      :ok
    end

    assert Lagrange.Loop.Train.lander(ctx.root, [], start) == :started

    assert_received :started
  end

  # A trunk pre-push that refuses a head with no precommit row in the pushing checkout's
  # ledger, or every head with `refuse: true`.
  defp pre_push!(root, dir, refuse \\ false) do
    hooks = Path.join(dir, "hooks")
    File.mkdir_p!(hooks)
    hook = Path.join(hooks, "pre-push")
    check = if refuse, do: "false", else: ~s(grep -q "^precommit\t$sha\t" _build/precommit.passed)

    File.write!(hook, """
    #!/bin/sh
    while read _l sha _r _o; do
      #{check} || { echo "precommit has no recorded pass on $sha; run mix precommit"; exit 1; }
    done
    """)

    File.chmod!(hook, 0o755)
    git!(root, ["config", "core.hooksPath", hooks])
  end

  describe "coding-loop/FR-10308" do
    @tag scenario: "coding-loop/FR-10308/S1"
    test "the pushed M carries its precommit pass in the base checkout before the push", ctx do
      pre_push!(ctx.root, ctx.dir)

      assert {:ok, m} = Land.land(ctx.root, ctx.wt, "loop/c/x", "main", subject: "c", push: true)
      assert git!(ctx.origin, ["rev-parse", "main"]) == m
      assert Gatehouse.Gates.passed?("precommit", m, ctx.root)
    end

    @tag scenario: "coding-loop/FR-10308/S2"
    test "a land grade the harness failed is a harness verdict, never a gate red", ctx do
      old = git!(ctx.root, ["rev-parse", "refs/heads/main"])
      harness = fn _wt -> %{passed: false, findings: [], failing: [], exit: 75} end

      assert {:error, :harness, %{exit: 75}} =
               Land.land(ctx.root, ctx.wt, "loop/c/x", "main", subject: "c", grade: harness)

      assert git!(ctx.root, ["rev-parse", "refs/heads/main"]) == old
    end

    @tag scenario: "coding-loop/FR-10308/S3"
    test "a landing push refused for a missing pass requeues the change, never parks", %{
      dir: dir
    } do
      {root, origin} = loop_world(dir, "precommit")
      old = git!(origin, ["rev-parse", "main"])
      pre_push!(root, dir, true)

      {{:ok, :waiting, loop}, _} =
        run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok 1"}}], review: [verdict("pass")])

      assert git!(origin, ["rev-parse", "main"]) == old
      assert events(loop, "finish_parked") == []
      assert [%{data: %{"landing" => "no_pass"}}] = events(loop, HarnessVerdict.requeued())
    end

    # The git shim answers a push as `timeout` does: exit 124 with nothing sent.
    @tag scenario: "coding-loop/FR-10308/S5"
    test "a landing push killed at its time limit requeues the change, never parks", %{dir: dir} do
      {root, origin} = loop_world(dir, "precommit")
      old = git!(origin, ["rev-parse", "main"])
      shim = Path.join(dir, "git-shim")

      File.write!(shim, """
      #!/bin/sh
      [ "$3" = push ] && exit 124
      exec #{System.find_executable("git")} "$@"
      """)

      File.chmod!(shim, 0o755)
      Gatehouse.Config.put_scoped(:git, shim)

      {{:ok, :waiting, loop}, _} =
        run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok 1"}}], review: [verdict("pass")])

      assert git!(origin, ["rev-parse", "main"]) == old
      assert events(loop, "finish_parked") == []
      assert [%{data: %{"landing" => "push_timeout"}}] = events(loop, HarnessVerdict.requeued())
    end
  end

  defp git!(dir, args), do: Lagrange.Loop.Case.git!(dir, args, Git.runner_env())
end
