# protects: coding-loop/FR-016, coding-loop/FR-10154 no contract, path or exclusive lock bounds what the watch starts; pause and priority do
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

  test "coding-loop/FR-016/S1 two changes that modify one resource and share a path both start in one tick",
       %{dir: dir} do
    shared = %{
      contract: contract_of([{"App.Stock.Item", "modified"}]),
      tasks: tasks(["1.1 Edit `lib/app/stock/item.ex` {tokens: 1000}"])
    }

    root =
      repo!(dir, %{
        "c" => planned("status: approved\n", shared),
        "d" => planned("status: approved\n", shared)
      })

    decision = tick(root)

    assert decision.start |> List.flatten() |> Enum.sort() == ["c", "d"]
    refute Enum.any?(decision.waiting, fn {_change, reason} -> reason =~ "lock" end)
  end

  test "coding-loop/FR-016/S2 an exclusive change starts beside a live loop", %{dir: dir} do
    root =
      repo!(dir, %{
        "e" => planned("status: approved\nexclusive: true\n"),
        "f" => planned()
      })

    live!(root, ["c"], ["shape:App.Stock.Item"])
    assert tick(root).start == [["e"], ["f"]]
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

  test "coding-loop/FR-016/S8 priority before number: 30 starts before 12, both in one tick",
       %{dir: dir} do
    shape = %{contract: contract_of([{"App.Stock.Item", "modified"}])}

    root =
      repo!(dir, %{
        "c12" => planned("status: approved\npriority: 2\n", shape),
        "c30" => planned("status: approved\npriority: 1\n", shape)
      })

    assert tick(root).start == [["c30"], ["c12"]]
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
