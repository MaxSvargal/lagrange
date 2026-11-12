# protects: coding-loop/FR-290 a loop diffs against the commit its worktree was cut from
defmodule Lagrange.Loop.ForkPointTest do
  use Lagrange.Loop.Case, async: false

  @human "[plan_approval: :human, models: [coder: \"opus\", planner: \"opus\", fallback: \"sonnet\"]]"
  @proposed "[proposed_contract: \"proposed/contract.yaml\"]"

  @tag scenario: "coding-loop/FR-290/S1"
  test "a plan worktree cut from a start point newer than the local base finds only its own paths",
       %{dir: dir} do
    root =
      repo!(dir, %{"c" => unplanned("status: approved\n")}, config: @human, openspec: @proposed)

    stale = git!(root, ["rev-parse", "HEAD"])
    write!(root, "lib/other.ex", "defmodule Other do\nend\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "other work"])
    git!(root, ["update-ref", "refs/remotes/origin/green", "HEAD"])
    git!(root, ["reset", "-q", "--hard", stale])

    {{:ok, outcome, loop}, _} =
      run_plan(root, "c", [%{write: plan_files("c")}])

    findings =
      for e <- events(loop),
          f <- List.wrap(e.data["findings"]),
          do: inspect(f)

    refute Enum.any?(findings, &(&1 =~ "lib/other.ex"))
    assert outcome == :converged
    [landed] = events(loop, "plan_landed")
    touched = git!(root, ["show", "--name-only", "--format=", landed.data["commit"]])

    assert touched
           |> String.split("\n", trim: true)
           |> Enum.all?(&String.starts_with?(&1, "openspec/changes/c/"))
  end
end
