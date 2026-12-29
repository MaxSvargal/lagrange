# protects: coding-loop/FR-2104 a change starts on the tasks its unmet dependencies do not hold
defmodule Lagrange.Loop.HeldTaskStartTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Tasks

  defp b, do: planned("status: approved\n", %{tasks: tasks(["1.1 Ledger in `lib/b/ledger.ex`"])})

  defp c,
    do:
      planned("status: approved\ndepends_on: [b]\n", %{
        tasks: tasks(["1.1 Form in `lib/c/form.ex`", "1.2 Post through `lib/b/ledger.ex`"])
      })

  @tag scenario: "coding-loop/FR-2104/S1"
  test "coding-loop/FR-2104/S1 the watch starts a change with a free task and its loop skips the held one",
       %{dir: dir} do
    root = repo!(dir, %{"b" => b(), "c" => c()})

    assert tick(root).start |> List.flatten() |> Enum.sort() == ["b", "c"]

    assert {[%{id: "1.1"}], [{%{id: "1.2"}, reason}]} = Tasks.pick(root, "c")
    assert reason == "held by its dependency b, which has not landed"
  end

  @tag scenario: "coding-loop/FR-2104/S2"
  test "coding-loop/FR-2104/S2 a dependency in the loop's own line holds no task", %{dir: dir} do
    root = repo!(dir, %{"b" => b(), "c" => c()})

    assert {[%{id: "1.1"}, %{id: "1.2"}], []} = Tasks.pick(root, "c", line: ["b", "c"])
  end

  @tag scenario: "coding-loop/FR-2104/S3"
  test "coding-loop/FR-2104/S3 a change whose every task is held waits", %{dir: dir} do
    held = planned("status: approved\ndepends_on: [b]\n", %{tasks: tasks(["1.1 Unnamed work"])})
    root = repo!(dir, %{"b" => b(), "c" => held})

    decision = tick(root)

    assert decision.start == [["b"]]
    assert {"c", "waiting on b"} in decision.waiting
  end

  # The shape of a real product tree on 2026-12-24: each dependency has only
  # its gates, a measurement, a deferred or a person's task left, some with
  # no path. `{нет поведения: ...}` is that product's own spelling.
  describe "coding-loop/FR-2104 a dependency with only its tail open" do
    @tails [
      "7.2 Gates: `mix precommit`, `openspec validate b --strict` {no-behavior: gates}",
      "7.2 Шлюзы: `mix precommit` {нет поведения: проверка шлюзов}",
      "7.2 {later: reconcile-later - scope cut} {нет поведения: передано} Compare the totals",
      "7.2 {person: person/001-sign.md} Sign the protocol"
    ]

    test "holds no task: the watch starts the dependent and its loop picks every task", %{
      dir: dir
    } do
      done = "- [x] 1.1 Ledger in `lib/b/ledger.ex`\n"

      for {tail, n} <- Enum.with_index(@tails) do
        b = planned("status: approved\n", %{tasks: done <> tasks([tail])})
        root = repo!(Path.join(dir, "tail#{n}"), %{"b" => b, "c" => c()})

        decision = tick(root)

        assert "c" in List.flatten(decision.start),
               "held by #{tail}: #{inspect(decision.waiting)}"

        assert {[%{id: "1.1"}, %{id: "1.2"}], []} = Tasks.pick(root, "c")
      end
    end

    test "a dependency with no plan holds, and the wait says so", %{dir: dir} do
      root = repo!(dir, %{"b" => planned("status: approved\n", %{tasks: nil}), "c" => c()})

      assert %{start: [], waiting: waiting} = tick(root)
      assert {"c", "waiting on b, which has no tasks.md yet"} in waiting
    end

    test "still holds what a behaviour task left open writes", %{dir: dir} do
      b =
        planned("status: approved\n", %{
          tasks: tasks(["1.1 Ledger in `lib/b/ledger.ex`", "7.2 Gates {no-behavior: gates}"])
        })

      root = repo!(dir, %{"b" => b, "c" => c()})

      assert "c" in List.flatten(tick(root).start)
      assert {[%{id: "1.1"}], [{%{id: "1.2"}, _}]} = Tasks.pick(root, "c")
    end
  end
end
