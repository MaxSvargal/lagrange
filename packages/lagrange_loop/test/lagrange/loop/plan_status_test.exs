# protects: coding-loop/FR-316 a plan run never lowers a status and never plans work already planned
# protects: coding-loop/FR-317 plan output reaches the base only through the landing
defmodule Lagrange.Loop.PlanStatusTest do
  use Lagrange.Loop.Case, async: false

  require Ash.Query

  @models "models: [coder: \"opus\", planner: \"opus\", reviewer: \"sonnet\", fallback: \"sonnet\"]"
  @auto "[plan_approval: :auto, #{@models}]"

  defp plan_loops(root) do
    Lagrange.Loop.Store.Loop
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "plan")
    |> Ash.read!()
  end

  @tag scenario: "coding-loop/FR-316/S1"
  test "an approved change with tasks and no design is not planned", %{dir: dir} do
    change = %{
      meta: "status: approved\n",
      spec: "## ADDED Requirements\n",
      contract: contract_of([]),
      tasks: "## 1. Work\n\n- [x] 1.1 Done the work\n- [ ] 1.2 Do the rest {tokens: 1000}\n"
    }

    root = repo!(dir, %{"c" => change}, config: @auto, openspec: "[validate: [\"true\"]]")

    for _ <- 1..3, do: assert(tick(root).plan == [])
    refute_received {:started, "plan", _, _}
    assert plan_loops(root) == []

    git!(root, ["rm", "-q", "openspec/changes/c/tasks.md"])
    git!(root, ["commit", "-q", "-m", "c: drop tasks"])
    assert tick(root).plan == ["c"]
  end

  @tag scenario: "coding-loop/FR-316/S1"
  test "an approved change with open tasks only and no design is not planned", %{dir: dir} do
    change = %{
      meta: "status: approved\n",
      spec: "## ADDED Requirements\n",
      tasks: tasks(["1.1 Do the work {tokens: 1000}"])
    }

    root = repo!(dir, %{"c" => change}, config: @auto, openspec: "[validate: [\"true\"]]")

    assert tick(root).plan == []
  end

  @tag scenario: "coding-loop/FR-316/S1"
  test "plan: ready does not override a ticked task", %{dir: dir} do
    change = %{
      meta: "status: draft\nplan: ready\n",
      spec: "## ADDED Requirements\n",
      tasks: "## 1. Work\n\n- [x] 1.1 Done the work\n- [ ] 1.2 Do the rest {tokens: 1000}\n"
    }

    root =
      repo!(dir, %{"c" => change},
        config: "[plan_approval: :human, #{@models}]",
        openspec: "[validate: [\"true\"]]"
      )

    assert tick(root).plan == []
  end

  @tag scenario: "coding-loop/FR-316/S1"
  test "a change past approved is not planned", %{dir: dir} do
    root =
      repo!(dir, %{"c" => unplanned("status: in-progress\nplan: ready\n")},
        config: @auto,
        openspec: "[validate: [\"true\"]]"
      )

    assert tick(root).plan == []
  end
end
