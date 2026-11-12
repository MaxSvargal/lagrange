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

  @openspec "[proposed_contract: \"proposed/contract.yaml\", validate: [\"true\"]]"
  @proposal "# c\n\nAdds a reorder level to App.Stock.Item in the stock app.\n"
  @req "x/FR-#{100 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a reorder level

  The stock app SHALL keep a reorder level per item.

  #### Scenario: a level {##{@req}/S1}
  - **WHEN** an item is saved with a level
  - **THEN** the level is kept
  """

  defp approved(dir) do
    repo!(dir, %{"c" => unplanned("status: approved\n")},
      config: @auto,
      openspec: @openspec,
      files: %{
        "openspec/changes/c/proposal.md" => @proposal,
        "openspec/changes/c/specs/x/spec.md" => @spec_text
      }
    )
  end

  defp plan(extra \\ %{}),
    do:
      Map.merge(
        plan_files(
          "c",
          ["1.1 Do the work {tokens: 1000}"],
          contract_of([{"App.Stock.Item", "modified"}], ["stock"])
        ),
        extra
      )

  defp base_meta(root), do: git!(root, ["show", "main:openspec/changes/c/.openspec.yaml"])

  @tag scenario: "coding-loop/FR-316/S2"
  test "a blocked plan keeps the approval and stays on its branch", %{dir: dir} do
    root = approved(dir)
    start = git!(root, ["rev-parse", "main"])

    finding = %{
      "file" => "openspec/changes/c/tasks.md",
      "line" => 3,
      "message" => "1.1 adds a report"
    }

    {{:ok, _outcome, loop}, _} =
      run_plan(root, "c", [%{write: plan()}], review: [verdict("block", [finding])])

    branch = "plan/c/#{String.slice(loop.id, 0, 8)}"
    assert base_meta(root) =~ "status: approved"
    assert git!(root, ["rev-parse", "main"]) == start
    assert git!(root, ["show", "#{branch}:openspec/changes/c/tasks.md"]) =~ "1.1 Do the work"

    assert git!(root, ["show", "#{branch}:openspec/changes/c/.openspec.yaml"]) =~
             "status: approved"

    assert [item] = Lagrange.Loop.Inbox.items(root)
    assert item.kind == "question"
    assert item.reason =~ branch
    assert item.reason =~ "1.1 adds a report"
    assert events(loop, "plan_landed") == []
  end

  @tag scenario: "coding-loop/FR-316/S3"
  test "a planner turn that writes status: draft does not lower the status", %{dir: dir} do
    root = approved(dir)
    yaml = "openspec/changes/c/.openspec.yaml"
    lowered = String.replace(meta(root, "c"), "status: approved", "status: draft")

    {{:ok, :converged, loop}, _} =
      run_plan(root, "c", [%{write: plan(%{yaml => lowered})}], review: [verdict("pass")])

    assert base_meta(root) =~ "status: approved"
    assert [%{data: %{"written" => "draft", "kept" => "approved"}}] = events(loop, "status_kept")
  end

  @tag scenario: "coding-loop/FR-317/S1"
  test "a landed plan reaches the base as one merge of its branch", %{dir: dir} do
    root = approved(dir)
    start = git!(root, ["rev-parse", "main"])

    {{:ok, :converged, loop}, _} =
      run_plan(root, "c", [%{write: plan()}], review: [verdict("pass")])

    [landed] = events(loop, "plan_landed")
    m = landed.data["merge"]
    assert git!(root, ["rev-list", "--first-parent", "#{start}..main"]) == m
    assert git!(root, ["rev-parse", "main"]) == m
    assert git!(root, ["rev-parse", "#{m}^1"]) == start
    assert git!(root, ["rev-parse", "#{m}^2"]) == landed.data["commit"]
  end

  @tag scenario: "coding-loop/FR-317/S2"
  test "a plan whose landing gate is red leaves the base alone", %{dir: dir} do
    root = approved(dir)
    start = git!(root, ["rev-parse", "main"])

    landing_red = fn wt, _gate, _base, _opts ->
      check = check(wt)

      if git!(wt, ["log", "-1", "--format=%B"]) =~ "Approved-By: runner",
        do: %{
          check
          | passed: false,
            failing: ["format"],
            findings: [%{step: "format", file: "x", line: 1, message: "red", fix: nil}]
        },
        else: check
    end

    {{:ok, :waiting, loop}, _} =
      run_plan(root, "c", [%{write: plan()}], review: [verdict("pass")], check: landing_red)

    assert git!(root, ["rev-parse", "main"]) == start
    assert [_] = events(loop, "plan_not_landed")
  end
end
