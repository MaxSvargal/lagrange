defmodule Lagrange.Loop.ProductPersonMarkerTest do
  # protects: a task carrying a product's own person marker is never handed
  # to a coder (coding-loop/FR-891).
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Tasks

  @reason "attended: a person does this task, not the unattended loop"
  @lines ["2.3 Build it", "2.4 Lower the baseline (PERSON-COMMIT)"]

  @tag scenario: "coding-loop/FR-891/S1"
  test "coding-loop/FR-891/S1 a product marker makes a task attended", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(@lines)}},
        openspec: ~s([person_markers: ["PERSON-COMMIT"]])
      )

    assert {[%{id: "2.3"}], [{%{id: "2.4"}, @reason}]} = Tasks.pick(root, "c")
  end

  @tag scenario: "coding-loop/FR-891/S1"
  test "a marker on a note under the task makes it attended", %{dir: dir} do
    body = tasks(["2.3 Build it", "2.4 Lower the baseline"]) <> "  PERSON-COMMIT\n"

    root =
      repo!(dir, %{"c" => %{tasks: body}}, openspec: ~s([person_markers: ["PERSON-COMMIT"]]))

    assert {[%{id: "2.3"}], [{%{id: "2.4"}, @reason}]} = Tasks.pick(root, "c")
  end

  @tag scenario: "coding-loop/FR-891/S2"
  test "coding-loop/FR-891/S2 no setting keeps today's reading", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(@lines)}})

    assert {[%{id: "2.3"}, %{id: "2.4"}], []} = Tasks.pick(root, "c")
  end
end
