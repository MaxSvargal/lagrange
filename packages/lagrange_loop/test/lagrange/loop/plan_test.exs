# protects: coding-loop/FR-017 the watch starts a plan run for an unplanned change and its plan lands on the base
defmodule Lagrange.Loop.PlanTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Stand.ScriptedAgent

  @human "[plan_approval: :human, models: [coder: \"opus\", planner: \"opus\", fallback: \"sonnet\"]]"
  @proposed "[proposed_contract: \"proposed/contract.yaml\"]"

  defp change_file(root, change, name),
    do: Path.join([root, "openspec", "changes", change, name])

  test "coding-loop/FR-017/S1 a draft without tasks: one plan run, and its plan lands as a draft",
       %{dir: dir} do
    root = repo!(dir, %{"c" => unplanned()}, config: @human, openspec: @proposed)

    decision = tick(root)
    assert decision.start == []
    assert decision.plan == ["c"]
    assert_received {:started, "plan", ["c"], opts}
    assert tick(root).plan == []

    # The run is the tick's loop: a change has one live loop (`coding-loop/FR-293`).
    {{:ok, :converged, loop}, _script} =
      run_plan(root, "c", [%{write: plan_files("c")}], loop: opts[:loop])

    assert File.exists?(change_file(root, "c", "design.md"))
    assert File.exists?(change_file(root, "c", "tasks.md"))
    assert File.exists?(change_file(root, "c", "proposed/contract.yaml"))
    assert meta(root, "c") =~ "status: draft"
    refute File.dir?(Path.join([root, "openspec", "changes", "archive"]))
    assert [%{data: %{"approved" => false}}] = events(loop, "plan_landed")
    assert git!(root, ["status", "--porcelain"]) == ""
  end

  test "coding-loop/FR-017/S2 a planner edits a spec: the check names it and the repair resumes",
       %{dir: dir} do
    root = repo!(dir, %{"c" => unplanned()}, config: @human, openspec: @proposed)
    spec = "openspec/changes/c/specs/x/spec.md"

    {{:ok, :converged, _loop}, script} =
      run_plan(root, "c", [
        %{write: Map.put(plan_files("c"), spec, "## ADDED Requirements\nwidened\n")},
        %{write: %{spec => "## ADDED Requirements\n"}}
      ])

    [first, repair | _] = ScriptedAgent.requests(script)
    assert repair.resume == first.session
    assert repair.prompt =~ spec
    assert repair.prompt =~ "the plan changes the change's specs"
    assert File.read!(Path.join(root, spec)) == "## ADDED Requirements\n"
  end

  test "coding-loop/FR-017/S3 a planned draft starts no plan run", %{dir: dir} do
    root = repo!(dir, %{"c" => planned("status: draft\n")}, config: @human)

    assert tick(root).plan == []
  end

  test "coding-loop/FR-017/S4 the first prompt invokes the product's planning skill, then its replan skill",
       %{dir: dir} do
    skills = %{
      ".claude/skills/openspec-propose/SKILL.md" => "---\nname: openspec-propose\n---\n",
      ".claude/skills/openspec-update-change/SKILL.md" =>
        "---\nname: openspec-update-change\n---\n"
    }

    root =
      repo!(dir, %{"c" => unplanned()},
        config: @human,
        openspec: @proposed,
        files: skills
      )

    {{:ok, :converged, _}, script} = run_plan(root, "c", [%{write: plan_files("c")}])
    [first] = ScriptedAgent.requests(script)
    assert first.prompt =~ "/openspec-propose c"

    yaml = change_file(root, "c", ".openspec.yaml")
    File.write!(yaml, File.read!(yaml) <> "plan: ready\n")
    git!(root, ["commit", "-q", "-am", "c: plan ready"])
    assert tick(root).plan == ["c"]
    # The run is the tick's loop: a change has one live loop (`coding-loop/FR-293`).
    assert_received {:started, "plan", ["c"], opts}

    revised = %{"openspec/changes/c/design.md" => "# Design\n\nRevised.\n"}
    {{:ok, :converged, _}, script} = run_plan(root, "c", [%{write: revised}], loop: opts[:loop])
    [again] = ScriptedAgent.requests(script)
    assert again.prompt =~ "/openspec-update-change c"
    refute meta(root, "c") =~ "plan: ready"
  end

  test "coding-loop/FR-017/S5 under auto an unplanned draft waits for the person's approval",
       %{dir: dir} do
    root = repo!(dir, %{"c" => unplanned()})

    assert tick(root).plan == []

    yaml = change_file(root, "c", ".openspec.yaml")
    File.write!(yaml, String.replace(File.read!(yaml), "status: draft", "status: approved"))
    git!(root, ["commit", "-q", "-am", "approve c"])

    assert tick(root).plan == ["c"]
  end

  test "coding-loop/FR-017/S6 a task above the share and a task without an estimate fail the check",
       %{dir: dir} do
    root =
      repo!(dir, %{"c" => unplanned()},
        config:
          "[plan_approval: :human, session_tokens: 220_000, models: [coder: \"opus\", fallback: \"sonnet\"]]",
        openspec: @proposed
      )

    oversized =
      plan_files("c", ["1.1 Small {tokens: 1000}", "1.2 Large {tokens: 70000}", "1.3 Unsized"])

    {{:ok, :converged, _}, script} =
      run_plan(root, "c", [%{write: oversized}, %{write: plan_files("c")}])

    [first, repair | _] = ScriptedAgent.requests(script)
    assert repair.resume == first.session
    assert repair.prompt =~ "task 1.2 estimates 70000 tokens, above 55000"
    assert repair.prompt =~ "task 1.3 has no {tokens: N} estimate"
    refute repair.prompt =~ "task 1.1"
  end

  test "coding-loop/FR-017/S7 a replan with a note resumes the change's planner session",
       %{dir: dir} do
    root = repo!(dir, %{"c" => unplanned()}, config: @human, openspec: @proposed)

    {{:ok, :converged, _}, script} =
      run_plan(root, "c", [%{write: plan_files("c"), calls: [60_000]}])

    [planned] = ScriptedAgent.requests(script)

    revised = %{"openspec/changes/c/design.md" => "# Design\n\nRevised.\n"}

    {{:ok, :converged, loop}, script} =
      run_plan(root, "c", [%{write: revised}], notes: ["split the lot task"])

    [replan] = ScriptedAgent.requests(script)
    assert replan.resume == planned.session
    assert replan.model == planned.model
    assert replan.prompt =~ "split the lot task"
    assert [%{data: %{"session" => session}}] = events(loop, "planner_resumed")
    assert session == planned.session
  end
end
