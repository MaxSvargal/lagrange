# protects: coding-loop/FR-453 a model call weighs its tokens by their price share, and the context wall reads the context unweighted
defmodule Lagrange.Loop.WeightedSpendTest do
  use Lagrange.Loop.Case, async: true

  @call %{input: 1_000, cache_creation: 2_000, cache_read: 100_000, output: 3_000}

  defp root!(dir, config \\ "[]"),
    do: repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}}, config: config)

  @tag scenario: "coding-loop/FR-453/S1"
  test "a call is weighted by the default price shares", %{dir: dir} do
    root = root!(dir)

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "done"}, calls: [@call]}])

    assert [%{data: turn}] = events(loop, "turn")

    assert {turn["input"], turn["cache_creation"], turn["cache_read"], turn["output"]} ==
             {1_000, 2_000, 100_000, 3_000}

    assert turn["weighted"] == 28_500
    assert [%{data: %{"weighted" => 28_500}}] = events(loop, "closed")
  end

  @tag scenario: "coding-loop/FR-453/S2"
  test "the weights come from the budget setting", %{dir: dir} do
    root =
      root!(
        dir,
        "[budget: [weights: [input: 1.0, cache_creation: 2.0, cache_read: 0.05, output: 5.0]]]"
      )

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "done"}, calls: [@call]}])

    assert [%{data: %{"weighted" => 25_000}}] = events(loop, "turn")
  end

  @tag scenario: "coding-loop/FR-453/S3"
  test "the context wall reads the context, not the weighted tokens", %{dir: dir} do
    root = root!(dir, "[repairs: 0]")

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "wip"},
          calls: [
            %{input: 2, cache_creation: 20_000, cache_read: 0, output: 0},
            %{input: 2, cache_creation: 1_000, cache_read: 229_000, output: 0}
          ]
        }
      ])

    [first] = Lagrange.Loop.Stand.ScriptedAgent.requests(script)
    assert first.halted
    assert [%{data: %{"kind" => "hard"}}] = events(loop, "overflow")
  end

  @tag scenario: "coding-loop/FR-376/S6"
  test "a call whose output grows counts its largest output once", %{dir: dir} do
    root = root!(dir, "[session_tokens: 200_000, session_spend: 0.071]")
    call = %{input: 1_000, cache_creation: 2_000, cache_read: 100_000, outputs: [10, 40, 120]}

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "done"}, calls: [call], blocks: 3}])

    assert [%{data: turn}] = events(loop, "turn")
    assert turn["output"] == 120
    assert turn["weighted"] == 14_100
    # The session counter agrees: 14100 is under the 14200 cap (summing the events gives 14350).
    assert [run] = runs(loop)
    assert run.state == :converged
  end
end
