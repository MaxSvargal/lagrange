defmodule Lagrange.Loop.TurnFiguresTest do
  # protects: a turn's output comes from its result event, and status shows a
  # session's start context beside its budget and the ramp-up as re-read
  # tokens.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Status

  @stream Path.expand("../../fixtures/loop/streams/usage_peak.jsonl", __DIR__)

  @tag scenario: "coding-loop/FR-244/S1"
  test "output tokens come from the result event", %{dir: dir} do
    stream = @stream |> File.stream!() |> Enum.map(&JSON.decode!/1)
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, replay: stream}])

    [turn] = events(loop, "turn")
    assert turn.data["output"] == 316
  end

  @tag scenario: "coding-loop/FR-244/S2"
  test "the start context stands beside the budget, the ramp-up apart", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: "[session_tokens: 220_000]")

    note = %{
      "partial" => true,
      "done" => "nothing yet",
      "learned" => "nothing",
      "fragile" => "nothing",
      "next" => "write it",
      "not_done" => "waits for another change",
      "waits_on" => "other-change"
    }

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [%{calls: [29_559, 34_569], output: 100, note: note}])

    [turn] = events(loop, "turn")
    assert turn.data["start_context"] == 29_559

    assert Status.report(root) =~
             ~r/ramp-up 65128 re-read, .*start 29559, peak 34569, budget 220000, 185431 left/
  end
end
