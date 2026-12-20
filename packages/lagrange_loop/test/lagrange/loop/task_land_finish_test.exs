# protects: coding-loop/FR-10310 the finish reviews a change from the base of its first landed task
defmodule Lagrange.Loop.TaskLandFinishTest do
  use Lagrange.Loop.Case, async: true

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"]]"
  @req "x/FR-#{200 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  @tag scenario: "coding-loop/FR-10310/S1"
  test "the last task's finish reviews the landed and the new task together", %{dir: dir} do
    change =
      planned("status: approved\n", %{
        tasks:
          tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}", "1.2 Edit `lib/c2.ex` {tokens: 1000}"]),
        spec: @spec_text
      })

    root = repo!(dir, %{"c" => change}, config: @config)
    review = ScriptedAgent.start([verdict("pass"), verdict("pass")])

    {{:ok, :converged, loop}, _} =
      run_loop(
        root,
        ["c"],
        [%{write: %{"lib/c1.ex" => "ok 1"}}, %{write: %{"lib/c2.ex" => "ok 2"}}],
        review: review
      )

    assert [%{data: %{"task" => "1.1"}}] = events(loop, "task_landed")
    finish = List.last(ScriptedAgent.requests(review))
    assert finish.prompt =~ "lib/c1.ex"
    assert finish.prompt =~ "lib/c2.ex"
    assert git!(root, ["ls-tree", "--name-only", "main", "openspec/changes/archive/"]) =~ ~r/-c$/m
  end
end
