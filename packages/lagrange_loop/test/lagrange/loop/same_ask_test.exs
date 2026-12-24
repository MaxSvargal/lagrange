# protects: coding-loop/FR-286 runs waiting on the same ask alert once and a repeated limit fault keeps one item
# protects: coding-loop/FR-297 a same-ask hold a person lifted comes back when another run parks on the ask
defmodule Lagrange.Loop.SameAskTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, Spend}
  alias Lagrange.Loop.Store.{Hold, TaskRun}

  require Ash.Query

  # A waiting run on the loop that holds `change` (`coding-loop/FR-293`).
  defp parked!(root, change, ask) do
    loop = parked_loop!(root, change)

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: change, task: "1.1", branch: "b"},
        action: :start
      )

    Ash.update!(run, %{ask: ask, ref: "refs/loop/x/1.1"}, action: :park)
  end

  defp active(root) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(target == "change:c" and repo_root == ^root)
    |> Ash.read!()
  end

  @tag scenario: "coding-loop/FR-286/S1"
  test "three runs on one ask alert once and hold the change", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    runs =
      for id <- ~w(1a2b3c4d 5e6f7a8b 9c0d1e2f),
          do: parked!(root, "c", "harness fault: session #{id} ended after 12 calls")

    tick(root)
    tick(root)

    assert [alert] = Enum.filter(Inbox.items(root), &(&1.kind == "same_ask"))
    assert alert.reason =~ "harness fault: session"
    for run <- runs, do: assert(alert.reason =~ String.slice(run.id, 0, 8))

    assert [_] = active(root)
  end

  @tag scenario: "coding-loop/FR-297/S1"
  test "a lifted hold comes back when a fourth run parks on the ask", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    ask = &"harness fault: session #{&1} ended after 12 calls"
    for id <- ~w(1a2b3c4d 5e6f7a8b 9c0d1e2f), do: parked!(root, "c", ask.(id))
    tick(root)

    assert {:ok, 1} = Spend.resume(root, "c", "ann")
    tick(root)
    assert active(root) == []

    parked!(root, "c", ask.("3a4b5c6d"))
    tick(root)
    assert [hold] = active(root)
    assert hold.reason =~ "4 runs of change c wait on the same ask"
    assert [_] = Enum.filter(Inbox.items(root), &(&1.kind == "same_ask"))
  end

  @tag scenario: "coding-loop/FR-286/S2"
  test "a limit fault repeated twice keeps one open item", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: "[limit_wait: 1]")

    # A refusal whose reset is already past: retried at once, a fault on the third.
    refusal = %{
      replay: [
        %{
          "type" => "result",
          "is_error" => true,
          "result" => "5-hour limit reached|#{System.os_time(:second) - 100}",
          "session_id" => "s"
        }
      ]
    }

    for _ <- 1..2,
        do: {{:ok, :failed, _}, _} = run_loop(root, ["c"], List.duplicate(refusal, 3))

    assert [_] = Enum.filter(Inbox.items(root), &(&1.reason =~ "past its reset"))
  end
end
