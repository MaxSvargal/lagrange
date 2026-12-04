defmodule Lagrange.Loop.InboxWaitMarkerTest do
  # protects: coding-loop/FR-756 the wait leaves no stale marker.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.Item
  alias LagrangeTestKit.Within

  defp open!(root, reason),
    do:
      Ash.create!(
        Item,
        %{repo_root: root, kind: "question", addressee: "orchestrator", reason: reason},
        action: :open
      )

  @tag scenario: "coding-loop/FR-756/S4"
  test "the wait leaves no stale marker", %{dir: dir} do
    root = repo!(dir, %{})
    marker = Inbox.wait_marker(root, "s1")
    assert marker == Path.join(root, ".git/gatehouse/orchestrator-wait-s1")
    present = fn -> File.exists?(marker) end

    timed_out = Task.async(fn -> Inbox.wait(root, "orchestrator", 1, "s1") end)
    Within.until(present, label: "the marker")
    assert File.read!(marker) == System.pid() <> "\n"
    assert Task.await(timed_out, 3000) == :timeout
    refute File.exists?(marker)

    # A new item ends the wait at once; an item there before does not.
    open!(root, "old")
    woken = Task.async(fn -> Inbox.wait(root, "orchestrator", 30, "s1") end)
    Within.until(present, label: "the marker")
    assert Task.yield(woken, 1500) == nil
    open!(root, "new")
    assert Task.await(woken, 3000) == :item
    refute File.exists?(marker)

    # A run killed while it waits keeps its marker: it names the run's OS
    # process, which the Stop hook finds dead once that process is gone.
    killed = Task.async(fn -> Inbox.wait(root, "orchestrator", 30, "s1") end)
    Process.unlink(killed.pid)
    Within.until(present, label: "the marker")
    Process.exit(killed.pid, :kill)
    assert Task.yield(killed, 1000) == {:exit, :killed}
    assert File.read!(marker) == System.pid() <> "\n"
  end
end
