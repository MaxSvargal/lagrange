defmodule Lagrange.Loop.PlanPushTest do
  # protects: coding-loop/FR-933 a plan landing reaches the mirror as a code landing does
  use Lagrange.Loop.Case, async: true

  @models "models: [coder: \"opus\", planner: \"opus\", reviewer: \"sonnet\", fallback: \"sonnet\"]"
  @openspec "[proposed_contract: \"proposed/contract.yaml\", validate: [\"true\"]]"

  # An approved change without a plan in a loop clone of a bare mirror
  # whose `main` and `green` start at the fixture.
  defp fixture(dir, push) do
    root =
      repo!(dir, %{"c" => unplanned("status: approved\n")},
        config: "[push: #{push}, plan_approval: :auto, #{@models}]",
        openspec: @openspec
      )

    mirror = Path.join(dir, "mirror.git")
    git!(dir, ["init", "-q", "--bare", "-b", "main", mirror])
    git!(root, ["remote", "add", "origin", mirror])
    git!(root, ["push", "-q", "origin", "main", "main:green"])
    git!(root, ["fetch", "-q", "origin"])
    {root, mirror}
  end

  defp plan(root),
    do:
      run_plan(root, "c", [%{write: plan_files("c")}],
        review: [verdict("pass")],
        plan_validate: fn _dir, _change -> [] end
      )

  @tag scenario: "coding-loop/FR-933/S1"
  test "under push: true the plan landing is pushed to the mirror's main", %{dir: dir} do
    {root, mirror} = fixture(dir, true)
    {{:ok, :converged, loop}, _} = plan(root)

    assert [%{data: %{"pushed" => true, "merge" => merge}}] = events(loop, "plan_landed")
    assert git!(mirror, ["rev-parse", "main"]) == merge
    assert git!(root, ["rev-parse", "main"]) == merge
  end

  @tag scenario: "coding-loop/FR-933/S2"
  test "without push the plan lands on the local main only", %{dir: dir} do
    {root, mirror} = fixture(dir, false)
    before = git!(mirror, ["rev-parse", "main"])
    {{:ok, :converged, loop}, _} = plan(root)

    assert [%{data: %{"pushed" => false, "merge" => merge}}] = events(loop, "plan_landed")
    assert git!(root, ["rev-parse", "main"]) == merge
    assert git!(mirror, ["rev-parse", "main"]) == before
  end
end
