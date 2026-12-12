# protects: coding-loop/FR-2259 a same-ask hold on a usage-limit refusal
# lifts itself once its window passed; plain ExUnit because the hold, the
# parked runs and the lift are store rows across three modules
defmodule Lagrange.Loop.SameAskWindowTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Spend
  alias Lagrange.Loop.Store.{Event, Hold, TaskRun}

  require Ash.Query

  @ask "limit refused: every agent CLI account the turn may use is held for a usage limit until 2026-12-10T13:00Z"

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
    |> Ash.Query.filter(repo_root == ^root and target == "change:c")
    |> Ash.read!()
  end

  defp lifted(root) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind == "lifted" and change == "c")
    |> Ash.read!()
  end

  @tag scenario: "coding-loop/FR-2259/S1"
  test "the hold lifts once its window passed, once, and the lift is an event", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    for _ <- 1..3, do: parked!(root, "c", @ask)

    Spend.same_ask(root, [])
    assert [hold] = active(root)
    assert DateTime.compare(hold.until, ~U[2026-12-10 13:00:00Z]) == :eq

    assert Spend.lapse(root, ~U[2026-12-10 12:59:59Z]) == []
    assert [_] = active(root)

    assert [%{lifted_by: "window"}] = Spend.lapse(root, ~U[2026-12-10 13:00:00Z])
    assert active(root) == []
    assert [%{data: %{"hold" => "change:c", "until" => "2026-12-10T13:00:00Z"}}] = lifted(root)

    Spend.same_ask(root, [])
    assert active(root) == []
  end

  @tag scenario: "coding-loop/FR-2259/S2"
  test "a hold placed before the window was recorded lifts from its reason", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    Ash.create!(
      Hold,
      %{
        repo_root: root,
        target: "change:c",
        by: "loop",
        lifts: "resume --change c",
        reason:
          "held: 3 runs of change c wait on the same ask (1a2b3c4d, 5e6f7a8b, 9c0d1e2f): #{@ask}; " <>
            "answer one, then lift it with mix lagrange.loop resume --change c"
      },
      action: :place
    )

    assert [_] = Spend.lapse(root, ~U[2026-12-11 08:00:00Z])
    assert active(root) == []
  end

  @tag scenario: "coding-loop/FR-2259/S2"
  test "a refusal naming a later window holds the change again", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    for _ <- 1..3, do: parked!(root, "c", @ask)
    Spend.same_ask(root, [])
    Spend.lapse(root, ~U[2026-12-10 13:00:00Z])

    later = DateTime.utc_now() |> DateTime.add(3600) |> DateTime.truncate(:second)
    ask = String.replace(@ask, "2026-12-10T13:00Z", DateTime.to_iso8601(later))
    for _ <- 1..3, do: parked!(root, "c", ask)

    Spend.same_ask(root, [])
    assert [hold] = active(root)
    assert DateTime.compare(hold.until, later) == :eq
  end

  @tag scenario: "coding-loop/FR-2259/S1"
  test "a same-ask hold on any other ask stays until resumed", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    for id <- ~w(1a2b3c4d 5e6f7a8b 9c0d1e2f),
        do: parked!(root, "c", "harness fault: #{id} until 2026-12-10T13:00Z")

    Spend.same_ask(root, [])
    assert [%{until: nil}] = active(root)
    assert Spend.lapse(root, ~U[2026-12-11 08:00:00Z]) == []
  end
end
