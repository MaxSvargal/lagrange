# protects: coding-loop/FR-016, coding-loop/FR-10154 locks from the contracts, exclusive runs, pause and priority bound what the watch starts
defmodule Lagrange.Loop.LocksTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.{Hold, Loop}

  defp live!(root, changes, locks) do
    Ash.create!(
      Loop,
      %{
        repo_root: root,
        changes: changes,
        base: "main",
        kind: "code",
        locks: locks,
        owner: System.pid()
      },
      action: :start
    )
  end

  test "coding-loop/FR-016/S1 one shape at a time: D waits on the shape lock C's loop holds",
       %{dir: dir} do
    shape = %{contract: contract_of([{"App.Stock.Item", "modified"}])}

    root =
      repo!(dir, %{
        "c" => planned("status: approved\n", shape),
        "d" => planned("status: approved\n", shape)
      })

    decision = tick(root)

    assert decision.start == [["c"]]

    assert {"d", "waiting on the shape lock of App.Stock.Item held by c's loop"} in decision.waiting
  end

  test "coding-loop/FR-016/S2 an exclusive change waits for the live loop, then runs alone",
       %{dir: dir} do
    root =
      repo!(dir, %{
        "e" => planned("status: approved\nexclusive: true\n"),
        "f" => planned()
      })

    c = live!(root, ["c"], [])
    first = tick(root)
    assert first.start == []
    assert {"e", "waiting on an exclusive run held by c's loop"} in first.waiting
    assert {"f", "waiting behind exclusive change e"} in first.waiting

    Ash.update!(c, %{outcome: :converged}, action: :finish)

    second = tick(root)
    assert second.start == [["e"]]
    assert {"f", "waiting on an exclusive run held by e's loop"} in second.waiting

    assert tick(root).start == []
  end

  test "coding-loop/FR-016/S3 a paused machine starts nothing until resume", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    hold =
      Ash.create!(Hold, %{repo_root: root, target: "all", reason: "paused", by: "person"},
        action: :place
      )

    paused = tick(root)
    assert paused.start == []
    assert [{"c", _reason}] = paused.waiting

    Ash.update!(hold, %{lifted_by: "person"}, action: :lift)
    assert tick(root).start == [["c"]]
  end

  test "coding-loop/FR-016/S5 plain reads and streams: both start", %{dir: dir} do
    read = %{contract: contract_of([{"App.Stock.Item", "read"}]), radius: "contained"}

    root =
      repo!(dir, %{
        "c" => planned("status: approved\nstream: stock\n", read),
        "d" => planned("status: approved\nstream: stock\n", read)
      })

    git!(root, ["update-ref", "refs/remotes/origin/green", "main"])
    assert tick(root).start == [["c"], ["d"]]
  end

  # SCR-002 of start-a-loop-when-a-change-is-approved.
  @tag scenario: "coding-loop/FR-10154/S1"
  test "coding-loop/FR-016/S7 two changes that both migrate: both start", %{dir: dir} do
    root =
      repo!(dir, %{
        "c" =>
          planned("status: approved\n", %{contract: contract_of([{"App.Stock.Lot", "added"}])}),
        "d" =>
          planned("status: approved\n", %{contract: contract_of([{"App.Ledger.Entry", "added"}])})
      })

    decision = tick(root)

    assert decision.start == [["c"], ["d"]]
    refute Enum.any?(decision.waiting, fn {_change, reason} -> reason =~ "migration" end)
  end

  test "coding-loop/FR-016/S7 a landing whose diff touches a migration path takes the lock" do
    assert Lagrange.Loop.Locks.migrates?(
             ["priv/repo/migrations/1_add.exs", "lib/a.ex"],
             ["priv/repo/migrations", "priv/resource_snapshots"]
           )

    refute Lagrange.Loop.Locks.migrates?(["lib/a.ex"], ["priv/repo/migrations"])
  end

  test "coding-loop/FR-016/S8 priority before number: 30 starts and 12 waits on its lock",
       %{dir: dir} do
    shape = %{contract: contract_of([{"App.Stock.Item", "modified"}])}

    root =
      repo!(dir, %{
        "c12" => planned("status: approved\npriority: 2\n", shape),
        "c30" => planned("status: approved\npriority: 1\n", shape)
      })

    decision = tick(root)

    assert decision.start == [["c30"]]

    assert {"c12", "waiting on the shape lock of App.Stock.Item held by c30's loop"} in decision.waiting
  end

  test "coding-loop/FR-016/S6 a finish for a shape change runs finish: [shape:] only when it held a shape lock",
       %{dir: dir} do
    marker = Path.join(dir, "shape-ran")

    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Do it"])}},
        config:
          "[models: [coder: \"opus\", fallback: \"sonnet\"], finish: [shape: [\"touch #{marker}\"]]]"
      )

    plain = live!(root, ["c"], [])

    {{:ok, :converged, _}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c.ex" => "ok"}}], loop: plain)

    refute File.exists?(marker)

    root2 =
      repo!(Path.join(dir, "two"), %{"c" => %{tasks: tasks(["1.1 Do it"])}},
        config:
          "[models: [coder: \"opus\", fallback: \"sonnet\"], finish: [shape: [\"touch #{marker}\"]]]"
      )

    shaped = live!(root2, ["c"], ["shape:App.Stock.Item", "migration"])

    {{:ok, :converged, loop}, _} =
      run_loop(root2, ["c"], [%{write: %{"lib/c.ex" => "ok"}}], loop: shaped)

    assert File.exists?(marker)
    assert [%{data: %{"status" => 0}}] = events(loop, "finish_shape")
  end
end
