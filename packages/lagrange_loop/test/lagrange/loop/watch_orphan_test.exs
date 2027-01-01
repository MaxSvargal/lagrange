defmodule Lagrange.Loop.WatchOrphanTest do
  # protects: coding-loop/FR-015 a change whose loops were only orphaned
  # starts again from its branch, a bounded number of times, and a refused
  # loop does not count as run once the base moved; coding-loop/FR-12501, a
  # branch gc removed to the attic is still where the change starts again.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Gc, Inbox}
  alias Lagrange.Loop.Store.{Event, Loop, LoopMove}
  alias Lagrange.Loop.Worktree

  @two %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First", "1.2 Second"])})}

  defp dead_pid do
    {pid, 0} = System.cmd("sh", ["-c", "echo $$"])
    String.trim(pid)
  end

  defp loop!(root, changes, owner) do
    Ash.create!(
      Loop,
      %{repo_root: root, changes: changes, base: "main", kind: "code", owner: owner},
      action: :start
    )
  end

  # `coding-loop/FR-293`: a change has one live loop, so each loop before the newest was
  # orphaned, as the watch's orphan pass leaves it, before the next one started.
  defp loops!(root, n, owner) do
    for i <- 1..n do
      loop = loop!(root, ["c"], owner)

      if i < n do
        Ash.create!(
          Event,
          %{loop_id: loop.id, repo_root: root, kind: "orphaned", data: %{"owner" => owner}},
          action: :record
        )

        LoopMove.finish(loop, :failed)
      else
        loop
      end
    end
  end

  defp branch!(root, loop, change) do
    branch = Worktree.branch(change, String.slice(loop.id, 0, 8))
    wt = Path.join(Path.dirname(root), "old-" <> String.slice(loop.id, 0, 8))
    git!(root, ["worktree", "add", "-q", "-b", branch, wt, "main"])
    path = "openspec/changes/#{change}/tasks.md"
    File.write!(Path.join(wt, path), File.read!(Path.join(wt, path)) |> tick_first())
    write!(wt, "lib/a.ex", "a")
    git!(wt, ["add", "-A"])
    git!(wt, ["commit", "-q", "-m", "#{change} 1.1: First"])
    branch
  end

  defp tick_first(text), do: String.replace(text, "- [ ] 1.1", "- [x] 1.1")

  @tag scenario: "coding-loop/FR-015/S4"
  test "an orphaned loop's change starts again from its branch, keeping closed tasks",
       %{dir: dir} do
    root = repo!(dir, @two)
    old = loop!(root, ["c"], dead_pid())
    branch = branch!(root, old, "c")
    tip = git!(root, ["rev-parse", branch])

    decision = tick(root)

    assert decision.start == [["c"]]
    assert [%{kind: "orphaned"}] = events(old, "orphaned")
    assert Ash.get!(Loop, old.id).outcome == :failed
    assert_received {:started, "code", ["c"], opts}
    assert opts[:from] == %{"c" => branch}
    [started] = events(opts[:loop], "watch_started")
    assert started.data["resumed"] == %{"c" => branch}

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/b.ex" => "b"}}], Keyword.take(opts, [:loop, :from]))

    resumed = Worktree.branch("c", String.slice(loop.id, 0, 8))
    assert git!(root, ["merge-base", "--is-ancestor", tip, resumed]) == ""
    assert subjects(root, resumed, tip) == ["C 1.2"]

    assert tick(root).start == []
  end

  @tag scenario: "coding-loop/FR-12501/S1"
  test "a change whose branch gc kept in the attic starts again from that work", %{dir: dir} do
    root = repo!(dir, @two)
    old = loop!(root, ["c"], dead_pid())
    branch = branch!(root, old, "c")
    tip = git!(root, ["rev-parse", branch])

    Ash.create!(
      Event,
      %{loop_id: old.id, repo_root: root, kind: "orphaned", data: %{"owner" => old.owner}},
      action: :record
    )

    LoopMove.finish(old, :failed)
    wt = Path.join(Path.dirname(root), "old-" <> String.slice(old.id, 0, 8))
    git!(root, ["worktree", "remove", "--force", wt])
    Gc.apply(root, Gc.plan(root, "main"))
    assert git!(root, ["branch", "--list", branch]) == ""

    assert tick(root).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    assert opts[:from] == %{"c" => "refs/loop-attic/" <> branch}

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/b.ex" => "b"}}], Keyword.take(opts, [:loop, :from]))

    resumed = Worktree.branch("c", String.slice(loop.id, 0, 8))
    assert subjects(root, resumed, tip) == ["C 1.2"]
  end

  @tag scenario: "coding-loop/FR-015/S4"
  test "an orphaned loop that left no branch starts again from the base", %{dir: dir} do
    root = repo!(dir, @two)
    loop!(root, ["c"], dead_pid())

    assert tick(root).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    refute Keyword.has_key?(opts, :from)
  end

  @tag scenario: "coding-loop/FR-015/S5"
  test "a loop that failed for another reason is never started again", %{dir: dir} do
    root = repo!(dir, @two)
    crashed = loop!(root, ["c"], System.pid())

    Ash.create!(
      Event,
      %{loop_id: crashed.id, repo_root: root, change: "c", kind: "crashed", data: %{}},
      action: :record
    )

    Ash.update!(crashed, %{outcome: :failed}, action: :finish)

    assert tick(root).start == []
    refute_received {:started, _, _, _}

    orphaned = loop!(root, ["c"], dead_pid())
    branch!(root, orphaned, "c")

    assert tick(root).start == []
    assert [_] = events(orphaned, "orphaned")
    refute_received {:started, _, _, _}
  end

  @tag scenario: "coding-loop/FR-015/S6"
  test "a change orphaned twice still starts again", %{dir: dir} do
    root = repo!(dir, @two)
    pid = dead_pid()
    loops!(root, 2, pid)

    assert tick(root).start == [["c"]]
  end

  @tag scenario: "coding-loop/FR-015/S6"
  test "a change orphaned three times in a row stays failed and asks a person", %{dir: dir} do
    root = repo!(dir, @two)
    pid = dead_pid()
    [_, _, newest] = loops!(root, 3, pid)
    run = String.slice(newest.id, 0, 8)

    assert tick(root).start == []
    refute_received {:started, _, _, _}
    assert tick(root).start == []

    assert [item] = Enum.filter(Inbox.items(root), &(&1.kind == "orphaned"))
    assert item.addressee == "person"
    assert item.change == "c"

    assert item.reason ==
             "its loops were orphaned 3 times in a row; the watch no longer restarts it: run it by hand with mix lagrange.loop run c --from #{run}"
  end

  @tag scenario: "coding-loop/FR-015/S6"
  test "a change orphaned by a busy or broken host waits out a backoff and starts again, never exhausted",
       %{dir: dir} do
    root = repo!(dir, @two)
    tail = "lagrange-lane-gate: 0 idle cores of 64, below the floor of 16 (load 64.02)\n"

    # As many host orphans as the orphan limit, under the daily ceiling of `coding-loop/FR-570`.
    for _ <- 1..Lagrange.Loop.Reap.limit() do
      loop = loop!(root, ["c"], "lagrange-loop-00000000")

      Ash.create!(
        Event,
        %{
          loop_id: loop.id,
          repo_root: root,
          kind: "orphaned",
          data: %{"owner" => loop.owner, "tail" => tail, "class" => "platform"}
        },
        action: :record
      )

      LoopMove.finish(loop, :failed)
    end

    decision = tick(root)
    assert decision.start == []
    assert [{"c", reason}] = decision.waiting
    assert reason =~ "the host or its build ended it"
    assert Enum.filter(Inbox.items(root), &(&1.kind in ["orphaned", "crashed"])) == []

    later = DateTime.add(DateTime.utc_now(), 2, :hour)
    assert tick(root, now: later).start == [["c"]]
  end

  @tag scenario: "coding-loop/FR-015/S7"
  test "a refused change stays out while the base is the commit it saw, and starts once it moves",
       %{dir: dir} do
    root = repo!(dir, @two)
    x = git!(root, ["rev-parse", "HEAD"])

    assert tick(root).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    assert opts[:loop].commit == x
    Ash.update!(opts[:loop], %{outcome: :refused}, action: :finish)

    assert tick(root).start == []
    refute_received {:started, _, _, _}

    write!(root, "lib/fix.ex", "fix")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "fix the base"])

    decision = tick(root)
    assert decision.commit != x
    assert decision.start == [["c"]]
    assert_received {:started, "code", ["c"], again}
    refute Keyword.has_key?(again, :from)
  end
end
