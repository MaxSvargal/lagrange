# protects: coding-loop/FR-374 gc and the orphan rule keep the worktree and branch of a loop whose task run waits on an ask, whatever the loop's outcome
defmodule Lagrange.Loop.GcParkedTest do
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Store.{Event, Loop, TaskRun}

  @ask "which sku keys the lot?\nthe spec names two"

  defp dead_pid do
    {pid, 0} = System.cmd("sh", ["-c", "echo $$"])
    String.trim(pid)
  end

  defp loop!(root, dir, owner) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: owner},
        action: :start
      )

    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    wt = Path.join(dir, "wt-" <> String.slice(loop.id, 0, 8))
    git!(root, ["worktree", "add", "-q", "-b", branch, wt, "main"])
    write!(wt, "lib/c.ex", "c")
    git!(wt, ["add", "-A"])
    git!(wt, ["commit", "-q", "-m", "c: task 1.1"])
    loop = Ash.update!(loop, %{worktree: wt}, action: :place)
    %{loop: loop, wt: wt, branch: branch}
  end

  defp run!(root, %{loop: loop, branch: branch}, task, state) do
    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: task, branch: branch},
        action: :start
      )

    case state do
      :running -> run
      :waiting -> Ash.update!(run, %{ask: @ask, ref: "refs/loop/x/#{task}"}, action: :park)
      :stalled -> Ash.update!(run, %{ask: @ask}, action: :stall)
      :converged -> Ash.update!(run, %{}, action: :converge)
      :failed -> Ash.update!(run, %{}, action: :fault)
    end
  end

  defp orphaned!(root, loop) do
    Ash.create!(
      Event,
      %{loop_id: loop.id, repo_root: root, kind: "orphaned", data: %{}},
      action: :record
    )

    Ash.update!(loop, %{outcome: :failed}, action: :finish)
  end

  defp gc(root, args),
    do: File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(["gc" | args]) end) end)

  defp branch?(root, b), do: git!(root, ["branch", "--list", b]) != ""

  for state <- [:waiting, :stalled] do
    @tag scenario: "coding-loop/FR-374/S1"
    test "an orphaned loop with a #{state} run keeps its worktree and branch", %{dir: dir} do
      root = repo!(dir, %{})
      l = loop!(root, dir, System.pid())
      run = run!(root, l, "1.1", unquote(state))
      orphaned!(root, l.loop)

      dry = gc(root, ["--dry-run"])
      out = gc(root, [])

      for o <- [dry, out] do
        assert o =~ "parked: run #{String.slice(run.id, 0, 8)} of loop #{l.loop.id}"
        assert o =~ "which sku keys the lot?"
        refute o =~ "the spec names two"
        refute o =~ "remove"
      end

      assert File.dir?(l.wt)
      assert branch?(root, l.branch)
      assert Ash.get!(TaskRun, run.id).state == unquote(state)
    end
  end

  @tag scenario: "coding-loop/FR-374/S2"
  test "an ended loop with no parked run loses its worktree and branch", %{dir: dir} do
    root = repo!(dir, %{})
    l = loop!(root, dir, System.pid())
    run!(root, l, "1.1", :converged)
    run!(root, l, "1.2", :failed)
    Ash.update!(l.loop, %{outcome: :failed}, action: :finish)

    out = gc(root, [])

    assert out =~ "removed worktree #{l.wt}"
    refute out =~ "parked:"
    refute File.dir?(l.wt)
    refute branch?(root, l.branch)
  end

  @tag scenario: "coding-loop/FR-374/S3"
  test "the orphan rule leaves a waiting run and gc keeps the loop's worktree", %{dir: dir} do
    root = repo!(dir, %{})
    l = loop!(root, dir, dead_pid())
    waiting = run!(root, l, "1.1", :waiting)
    run!(root, l, "1.2", :running)

    tick(root)
    gc(root, [])

    assert Ash.get!(Loop, l.loop.id).outcome == :failed
    assert [_] = events(l.loop, "orphaned")
    again = Ash.get!(TaskRun, waiting.id)
    assert {again.state, again.ask} == {:waiting, @ask}
    assert File.dir?(l.wt)
    assert branch?(root, l.branch)
  end
end
