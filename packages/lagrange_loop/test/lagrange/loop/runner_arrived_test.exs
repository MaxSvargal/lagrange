# protects: coding-loop/FR-640 a change that arrives with every task ticked is graded by the finish gate before its archive
defmodule Lagrange.Loop.RunnerArrivedTest do
  use Lagrange.Loop.Case, async: true

  @req "x/FR-#{300 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  @keyed """
  defmodule CTest do
    use ExUnit.Case

    @tag scenario: "#{@req}/S1"
    test "kept", do: assert(true)
  end
  """

  @tag scenario: "coding-loop/FR-640/S1"
  test "a resumed finished change is graded before its archive", %{dir: dir} do
    ticked = String.replace(tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]), "- [ ]", "- [x]")

    root =
      repo!(dir, %{"c" => planned("status: approved\n", %{tasks: ticked, spec: @spec_text})},
        config: "[models: [coder: \"opus\", fallback: \"sonnet\"]]",
        files: %{"lib/c1.ex" => "ok\n", "test/c_test.exs" => @keyed}
      )

    head = git!(root, ["rev-parse", "main"])

    check = fn wt, gate, _base, _opts ->
      c = check(wt)

      if gate == "prepush" do
        red = %{step: "test", file: nil, line: nil, message: "red", fix: nil, owner: "person"}
        %{c | findings: [red], passed: false, failing: ["test"]}
      else
        c
      end
    end

    {{:ok, _outcome, loop}, _} = run_loop(root, ["c"], [], review: [], check: check)

    assert [%{data: %{"passed" => false}}] = events(loop, "finish_gate")
    assert events(loop, "archived") == []
    assert Path.wildcard(Path.join(root, "openspec/changes/archive/*-c")) == []
    assert git!(root, ["rev-parse", "main"]) == head
  end
end
