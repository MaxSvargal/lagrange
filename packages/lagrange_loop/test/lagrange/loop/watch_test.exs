# protects: coding-loop/FR-015 the watch starts one loop per approved change whose dependencies are archived
defmodule Lagrange.Loop.WatchTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.{Hold, Loop}

  test "coding-loop/FR-015/S1 dependencies archived: one loop runs C and names the base's commit",
       %{dir: dir} do
    root = repo!(dir, %{"c" => planned("status: approved\ndepends_on: [b]\n")})
    archive!(root, "b")
    commit = git!(root, ["rev-parse", "HEAD"])

    first = tick(root)
    second = tick(root)

    assert first.start == [["c"]]
    assert second.start == []
    assert_received {:started, "code", ["c"], opts}
    refute_received {:started, _, _, _}
    [loop] = Loop |> Ash.read!() |> Enum.filter(&(&1.repo_root == root))
    assert loop.id == opts[:loop].id
    assert loop.commit == commit
    [event | _] = events(loop)
    assert event.kind == "watch_started"
    assert event.data["commit"] == commit
  end

  test "coding-loop/FR-015/S2 a dependency still open: B starts and C waits on B", %{dir: dir} do
    root =
      repo!(dir, %{
        "b" => planned(),
        "c" => planned("status: approved\ndepends_on: [b]\n")
      })

    decision = tick(root)

    assert decision.start == [["b"]]
    assert {"c", "waiting on b"} in decision.waiting

    assert Enum.any?(
             Lagrange.Loop.Inbox.items(root),
             &(&1.change == "c" and &1.reason == "waiting on b")
           )
  end

  test "coding-loop/FR-015/S3 a critical change starts like any other", %{dir: dir} do
    root = repo!(dir, %{"crit" => planned("status: approved\n", %{radius: "critical"})})

    assert tick(root).start == [["crit"]]
  end

  test "coding-loop/FR-011 a lifted pause starts work on the next tick of the same watch",
       %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    hold =
      Ash.create!(
        Hold,
        %{repo_root: root, target: "all", reason: "volume move", by: "orchestrator"},
        action: :place
      )

    paused = tick(root)
    assert paused.start == []
    assert {"c", "paused by orchestrator: volume move"} in paused.waiting
    refute_received {:started, _, _, _}

    Ash.update!(hold, %{lifted_by: "orchestrator"}, action: :lift)

    assert tick(root).start == [["c"]]
    assert_received {:started, "code", ["c"], _opts}
  end
end
