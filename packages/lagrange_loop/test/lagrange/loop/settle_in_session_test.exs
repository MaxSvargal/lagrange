defmodule Lagrange.Loop.SettleInSessionTest do
  # protects: coding-loop/FR-10402 a stop whose closing note names no block is
  # answered by the runner in the same session with the settle pass's line,
  # once, and opens no inbox item.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Inbox

  @done %{"done" => "a", "fragile" => "nothing", "next" => "nothing"}

  @table [
    {"nothing of mine is changed yet; let the runner's check judge the tree",
     "this is not a blocker: the runner's check judges the tree"},
    {"I stopped here", "name the block in your closing note as `blocked` with kind"}
  ]

  defp stop(why),
    do: %{
      "partial" => true,
      "done" => "nothing",
      "fragile" => "nothing",
      "not_done" => why,
      "next" => "go on"
    }

  @tag scenario: "coding-loop/FR-10402/S1"
  test "a canned stop is answered in its session, no item", %{dir: dir} do
    for {{why, line}, i} <- Enum.with_index(@table) do
      root = repo!(Path.join(dir, "r#{i}"), %{"c" => %{tasks: tasks(["1.1 One"])}})

      {{:ok, :converged, loop}, script} =
        run_loop(root, ["c"], [
          %{note: stop(why)},
          %{write: %{"lib/a.ex" => "a"}, note: @done}
        ])

      [first, second] = ScriptedAgent.requests(script)
      assert {why, second.resume} == {why, first.session}
      assert second.prompt =~ line
      assert [%{state: :converged, ask: nil}] = runs(loop)
      assert [%{data: %{"in_session" => true}}] = events(loop, "settled")
      assert Inbox.entries(root, []) == []
    end
  end

  @tag scenario: "coding-loop/FR-10402/S2"
  test "the same stop again parks with its ask", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    why = "let the runner's check judge the tree"

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{note: stop(why)}, %{write: %{"lib/a.ex" => "a"}, note: stop(why)}])

    assert [_, _] = ScriptedAgent.requests(script)
    assert [%{ask: "blocked: task 1.1: let the runner's check judge the tree"}] = runs(loop)
  end
end
