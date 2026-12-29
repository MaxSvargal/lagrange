defmodule Lagrange.Loop.StreamCoderParksTest do
  # protects: coding-loop/FR-1944 the stream breaker counts only the parks a coder
  # caused; harness faults, machine parks and waits never count toward a stream's park share.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.{Event, Hold, Item, Loop, TaskRun}

  defp event!(root, kind, data, run \\ nil) do
    Ash.create!(
      Event,
      %{
        repo_root: root,
        change: "gone",
        kind: kind,
        task_run_id: run && run.id,
        loop_id: run && run.loop_id,
        data: Map.put(data, "stream", "s")
      },
      action: :record
    )
  end

  defp run!(root, kind) do
    loop =
      Ash.create!(
        Loop,
        %{
          repo_root: root,
          changes: ["gone"],
          base: "main",
          kind: "code",
          commit: git!(root, ["rev-parse", "HEAD"])
        },
        action: :start
      )

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "gone", task: "9.1", branch: "loop/gone/x"},
        action: :start
      )

    run = Ash.update!(run, %{ask: "a park", kind: kind}, action: :park)
    Ash.update!(loop, %{outcome: :failed}, action: :finish)
    run
  end

  defp held(root),
    do: Hold |> Ash.read!() |> Enum.filter(&(&1.repo_root == root and is_nil(&1.lifted_at)))

  defp fix_items(root),
    do:
      Item
      |> Ash.read!()
      |> Enum.filter(&(&1.repo_root == root and &1.kind == "fix" and is_nil(&1.closed_at)))

  setup %{dir: dir} do
    root = repo!(dir, %{"next" => planned("status: approved\nstream: s\n")})
    for i <- 1..6, do: event!(root, "closed", %{"task" => "1.#{i}", "tokens" => 1000})
    {:ok, root: root}
  end

  @tag scenario: "coding-loop/FR-1944/S1"
  test "environment parks and harness faults leave the window and hold nothing", %{root: root} do
    event!(root, "harness_fault", %{"task" => "8.1"})

    event!(root, "verdict", %{
      "task" => "8.2",
      "verdict" => "waiting",
      "environment" => "not_ready"
    })

    event!(root, "verdict", %{
      "task" => "8.3",
      "verdict" => "waiting",
      "blocked_kind" => "missing_machine"
    })

    event!(root, "verdict", %{"task" => "8.4", "verdict" => "held", "hold" => "load"})
    event!(root, "verdict", %{"task" => "8.5", "verdict" => "waiting"}, run!(root, "harness"))
    event!(root, "verdict", %{"task" => "8.6", "verdict" => "waiting"}, run!(root, "base_moved"))

    event!(root, "verdict", %{
      "task" => "8.7",
      "verdict" => "waiting",
      "ask" => "the base main moved and conflicts with branch loop/x/1 in: mix.lock"
    })

    assert tick(root).start == [["next"]]
    assert held(root) == []
    assert fix_items(root) == []
  end

  @tag scenario: "coding-loop/FR-1944/S2"
  test "four coder parks of ten open the stream's fix item", %{root: root} do
    event!(root, "harness_fault", %{"task" => "8.1"})
    for i <- 1..3, do: event!(root, "verdict", %{"task" => "7.#{i}", "verdict" => "waiting"})
    event!(root, "verdict", %{"task" => "7.4", "verdict" => "waiting"}, run!(root, "agent"))

    assert tick(root).start == [["next"]]
    assert held(root) == []
    assert [item] = fix_items(root)
    assert item.key == "stream:park:s"
    assert item.reason =~ "parks 0.4 of its last 10 tasks"
  end
end
