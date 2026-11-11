defmodule Lagrange.Loop.LoopHealthTest do
  # protects: coding-loop/FR-271 a waiting change names its root cause and a
  # failed loop's change stays in the waiting list.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Config, Inbox}
  alias Lagrange.Loop.Store.{Event, Loop}

  defp loop!(root, changes, outcome) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: changes, base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    ended =
      Ash.create!(
        Event,
        %{loop_id: loop.id, repo_root: root, change: hd(changes), kind: "loop_ended", data: %{}},
        action: :record
      )

    {Ash.update!(loop, %{outcome: outcome}, action: :finish), ended}
  end

  defp waits(root),
    do: for(i <- Inbox.items(root), i.kind == "wait", into: %{}, do: {i.change, i.reason})

  @tag scenario: "coding-loop/FR-271/S1"
  test "a dependency finished but not archived is named as such", %{dir: dir} do
    root =
      repo!(dir, %{
        "a" => planned("status: approved\n", %{tasks: "## 1. Work\n\n- [x] 1.1 Done\n"}),
        "b" => planned("status: approved\ndepends_on: [a]\n")
      })

    loop!(root, ["a"], :converged)

    decision = tick(root)

    assert decision.start == []
    refute List.keymember?(decision.waiting, "a", 0)

    assert waits(root) == %{
             "b" => "waiting on a, which has no open task and is not archived"
           }
  end

  @tag scenario: "coding-loop/FR-271/S2"
  test "a chain names the first cause", %{dir: dir} do
    root =
      repo!(dir, %{
        "a" => planned("status: draft\n"),
        "b" => planned("status: approved\ndepends_on: [a]\n"),
        "c" => planned("status: approved\ndepends_on: [b]\n")
      })

    tick(root)

    assert waits(root)["b"] == "waiting on a, a draft"
    assert waits(root)["c"] == "waiting on b, which waits on a, a draft"
  end

  @tag scenario: "coding-loop/FR-271/S3"
  test "a failed loop's change stays in the waiting list", %{dir: dir} do
    root = repo!(dir, %{"d" => planned()})
    {loop, ended} = loop!(root, ["d"], :failed)
    at = ended.inserted_at |> DateTime.truncate(:second) |> DateTime.to_iso8601()

    decision = tick(root)

    assert decision.start == []
    refute_received {:started, _, _, _}

    reason =
      "its loop #{String.slice(loop.id, 0, 8)} ended failed at #{at}; the watch does not start it again"

    assert {"d", reason} in decision.waiting
    assert waits(root) == %{"d" => reason}
  end

  @tag scenario: "coding-loop/FR-271/S3"
  test "a dependency whose loop failed names that loop", %{dir: dir} do
    root =
      repo!(dir, %{"d" => planned(), "e" => planned("status: approved\ndepends_on: [d]\n")})

    {loop, _} = loop!(root, ["d"], :stalled)

    tick(root)

    assert waits(root)["e"] ==
             "waiting on d, whose loop #{String.slice(loop.id, 0, 8)} ended stalled"
  end

  test "health: holds the thresholds, each minutes key may be nil" do
    assert Enum.sort(Config.validate([])[:health]) ==
             [red_minutes: 120, stall_minutes: 30, tail_lines: 40, unit_retries: 1]

    assert Config.validate(health: [stall_minutes: nil])[:health][:stall_minutes] == nil

    assert_raise ArgumentError, ~r/stall_minutes/, fn ->
      Config.validate(health: [stall_minutes: -1])
    end

    assert_raise ArgumentError, ~r/unit_retries/, fn ->
      Config.validate(health: [unit_retries: nil])
    end
  end
end
