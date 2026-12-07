defmodule Lagrange.Loop.OrphanedInProgressTest do
  # protects: coding-loop/FR-346 a change left in-progress with no live run
  # is resumed from its branch when its loops were only orphaned or crashed
  # on the platform, and is otherwise reported once with its dependants.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Status
  alias Lagrange.Loop.Store.{Event, Loop, LoopMove}
  alias Lagrange.Loop.Worktree

  @b planned("status: in-progress\n", %{tasks: tasks(["1.1 First", "1.2 Second"])})
  @dep planned("status: approved\ndepends_on: [b]\n", %{tasks: tasks(["1.1 First"])})

  defp dead_pid do
    {pid, 0} = System.cmd("sh", ["-c", "echo $$"])
    String.trim(pid)
  end

  defp loop!(root, owner) do
    Ash.create!(
      Loop,
      %{repo_root: root, changes: ["b"], base: "main", kind: "code", owner: owner},
      action: :start
    )
  end

  # `coding-loop/FR-293`: a change has one live loop, so each loop before the newest was
  # orphaned, as the watch's orphan pass leaves it, before the next one started.
  defp loops!(root, n, owner) do
    for i <- 1..n do
      loop = loop!(root, owner)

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

  defp branch!(root, loop) do
    branch = Worktree.branch("b", String.slice(loop.id, 0, 8))
    wt = Path.join(Path.dirname(root), "old-" <> String.slice(loop.id, 0, 8))
    git!(root, ["worktree", "add", "-q", "-b", branch, wt, "main"])
    path = "openspec/changes/b/tasks.md"
    text = File.read!(Path.join(wt, path))
    File.write!(Path.join(wt, path), String.replace(text, "- [ ] 1.1", "- [x] 1.1"))
    write!(wt, "lib/a.ex", "a")
    git!(wt, ["add", "-A"])
    git!(wt, ["commit", "-q", "-m", "b 1.1: First"])
    branch
  end

  defp items(root), do: Enum.filter(Inbox.items(root), &(&1.kind == "in_progress"))

  defp wait(decision, id), do: decision.waiting |> List.keyfind(id, 0) |> elem(1)

  @tag scenario: "coding-loop/FR-346/S1"
  test "an in-progress change whose run was killed resumes from its branch", %{dir: dir} do
    root = repo!(dir, %{"b" => @b, "c" => @dep})
    old = loop!(root, dead_pid())
    branch = branch!(root, old)

    decision = tick(root)

    assert decision.start == [["b"]]
    assert_received {:started, "code", ["b"], opts}
    assert opts[:from] == %{"b" => branch}
    [started] = events(opts[:loop], "watch_started")
    assert started.data["resumed"] == %{"b" => branch}
    assert wait(decision, "c") =~ "b, an in-progress change with no live run"
    assert items(root) == []
  end

  @tag scenario: "coding-loop/FR-346/S2"
  test "an in-progress change with no loop is reported once with its dependants",
       %{dir: dir} do
    root = repo!(dir, %{"b" => @b, "c" => @dep, "d" => @dep})

    assert tick(root).start == []
    decision = tick(root)
    assert decision.start == []
    refute_received {:started, _, _, _}

    assert [item] = items(root)
    assert item.addressee == "orchestrator"
    assert item.change == "b"
    assert item.reason =~ "c, d"
    assert item.reason =~ "mix lagrange.loop run b"
    refute item.reason =~ "--from"

    for id <- ["c", "d"],
        do: assert(wait(decision, id) =~ "b, an in-progress change with no live run")

    assert Status.report(root) =~ "b: an in-progress change with no live run"
  end

  @tag scenario: "coding-loop/FR-346/S2"
  test "an in-progress change whose loop crashed on its merits is reported, not started",
       %{dir: dir} do
    root = repo!(dir, %{"b" => @b, "c" => @dep, "d" => @dep})
    crashed = loop!(root, System.pid())

    Ash.create!(
      Event,
      %{
        loop_id: crashed.id,
        repo_root: root,
        change: "b",
        kind: "crashed",
        data: %{"class" => "change", "error" => "boom"}
      },
      action: :record
    )

    Ash.update!(crashed, %{outcome: :failed}, action: :finish)

    assert tick(root).start == []
    assert tick(root).start == []
    assert items(root) == []
    assert [item] = Enum.filter(Inbox.items(root), &(&1.kind == "failed"))
    assert item.change == "b"
    assert item.reason =~ "mix lagrange.loop resume --change b"
    assert item.reason =~ "c, d wait on it"
  end

  @tag scenario: "coding-loop/FR-346/S3"
  test "the limit keeps the one item, and a manual run closes it", %{dir: dir} do
    root = repo!(dir, %{"b" => @b, "c" => @dep})
    pid = dead_pid()
    loops!(root, 3, pid)

    assert tick(root).start == []
    assert tick(root).start == []
    refute_received {:started, _, _, _}
    assert [_] = items(root)

    loop!(root, System.pid())

    assert tick(root).start == []
    assert items(root) == []
  end

  @tag scenario: "coding-loop/FR-346/S3"
  test "two orphanings still start it again", %{dir: dir} do
    root = repo!(dir, %{"b" => @b, "c" => @dep})
    pid = dead_pid()
    loops!(root, 2, pid)

    assert tick(root).start == [["b"]]
  end
end
