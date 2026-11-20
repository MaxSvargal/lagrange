# protects: coding-loop/FR-615 the check of a change's last open task names each delta scenario no test is keyed by
defmodule Lagrange.Loop.CheckUnkeyedScenariosTest do
  use Lagrange.Loop.Case, async: true

  @spec_text """
  ## ADDED Requirements

  ### Requirement: `x/FR-1` - a level

  The app SHALL keep a level.

  #### Scenario: kept {#x/FR-1/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept

  #### Scenario: shown {#x/FR-1/S2}
  - **WHEN** an item is read
  - **THEN** its level is shown
  """

  @keyed """
  defmodule ATest do
    use ExUnit.Case

    @tag scenario: "x/FR-1/S1"
    test "kept", do: assert(true)
  end
  """

  defp fixture(dir, tasks) do
    repo!(dir, %{"c" => %{tasks: tasks(tasks), spec: @spec_text}},
      files: %{"test/a_test.exs" => @keyed}
    )
  end

  @tag scenario: "coding-loop/FR-615/S1"
  test "the last task leaves one scenario unkeyed", %{dir: dir} do
    root = fixture(dir, ["1.1 First"])

    {{:ok, _outcome, loop}, _} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])

    assert [%{data: %{"passed" => false, "findings" => [finding]}} | _] = events(loop, "check")
    assert finding["step"] == "unkeyed_scenarios"
    assert finding["message"] =~ "x/FR-1/S2"
    refute finding["message"] =~ "x/FR-1/S1"
  end

  test "a task with another open after it is not held to the scenarios", %{dir: dir} do
    root = fixture(dir, ["1.1 First", "1.2 Second"])

    {{:ok, _outcome, loop}, _} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])

    assert [%{data: %{"passed" => true}} | _] = events(loop, "check")
  end
end
