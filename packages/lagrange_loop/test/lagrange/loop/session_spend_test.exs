# protects: coding-loop/FR-285 a session's total spend is bounded
# protects: coding-loop/FR-376 the spend cap counts each call once, by its call key
# protects: coding-loop/FR-296 a session resumed with an answer goes on from its recorded peak and spend
defmodule Lagrange.Loop.SessionSpendTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Stand.ScriptedAgent

  @tag scenario: "coding-loop/FR-285/S1"
  test "a session over its total halts and parks blocked", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}},
        config: "[session_tokens: 100_000, session_spend: 2, repairs: 0]"
      )

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: List.duplicate(%{input: 90_000, output: 0}, 5)}
      ])

    assert [turn] = events(loop, "turn")
    assert turn.data["input"] == 270_000
    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "blocked: task 1.1: "
    assert run.ask =~ "270000"
    assert run.ask =~ "200000"
  end

  @tag scenario: "coding-loop/FR-285/S2"
  test "a long healthy session passes the default wall", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}}, config: "[idle_rounds: false]")

    calls =
      for k <- 1..200,
          do: %{input: 2, cache_creation: 700, cache_read: 20_000 + 700 * (k - 1), output: 100}

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "done"}, calls: calls}])

    [first] = ScriptedAgent.requests(script)
    refute first.halted
    assert events(loop, "overflow") == []
    assert [%{data: turn}] = events(loop, "turn")
    assert turn["weighted"] == 1_171_900
    assert turn["turn_peak"] == 160_002

    contexts = Enum.sum(for c <- calls, do: c.input + c.cache_creation + c.cache_read)
    assert contexts == 18_070_400
    assert [run] = runs(loop)
    assert run.state == :converged
  end

  @tag scenario: "coding-loop/FR-285/S3"
  test "a runaway session halts at the default wall", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}}, config: "[idle_rounds: false]")

    call = %{input: 2, cache_creation: 400, cache_read: 100_000, output: 100}

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{calls: List.duplicate(call, 700)}])

    [first] = ScriptedAgent.requests(script)
    assert first.halted
    assert [%{data: %{"kind" => "total", "outcome" => "blocked"}}] = events(loop, "overflow")
    assert [%{data: turn}] = events(loop, "turn")
    assert turn["input"] == 576 * 2
    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "3457152"
    assert run.ask =~ "3454000"
  end

  @tag scenario: "coding-loop/FR-376/S1"
  test "a call of several events counts once", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}},
        config: "[session_tokens: 100_000, session_spend: 2, repairs: 0]"
      )

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "wip"},
          calls: List.duplicate(%{input: 90_000, output: 0}, 4),
          blocks: 3
        }
      ])

    [first] = ScriptedAgent.requests(script)
    assert first.halted
    assert [turn] = events(loop, "turn")
    assert turn.data["input"] == 270_000
    assert [%{data: %{"kind" => "total", "outcome" => "blocked"}}] = events(loop, "overflow")
    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "blocked: task 1.1: "
    assert run.ask =~ "270000"
    assert run.ask =~ "200000"
  end

  @tag scenario: "coding-loop/FR-376/S4"
  test "calls that reuse one message id each count against the cap", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}},
        config: "[session_tokens: 100_000, session_spend: 2, repairs: 0]"
      )

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "wip"},
          id: "msg-reused",
          calls: Enum.map([80_000, 85_000, 90_000, 95_000], &%{input: &1, output: 0}),
          blocks: 2
        }
      ])

    [first] = ScriptedAgent.requests(script)
    assert first.halted
    assert [turn] = events(loop, "turn")
    assert turn.data["input"] == 255_000
    assert [%{data: %{"kind" => "total", "outcome" => "blocked"}}] = events(loop, "overflow")
  end

  @tag scenario: "coding-loop/FR-376/S5"
  test "a turn halted at the budget peaks at the context that halted it", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}},
        config: "[session_tokens: 220_000, repairs: 0]"
      )

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "wip"},
          id: "msg-reused",
          calls: [100_000, 150_000, 230_000, 240_000],
          blocks: 2
        }
      ])

    [first] = ScriptedAgent.requests(script)
    assert first.halted
    assert [turn] = events(loop, "turn")
    assert turn.data["turn_peak"] == 230_000
    assert turn.data["input"] == 480_000
    assert [%{data: %{"kind" => "hard"}}] = events(loop, "overflow")
  end

  @tag scenario: "coding-loop/FR-376/S2"
  test "a turn under the cap is not halted", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}},
        config: "[session_tokens: 100_000, session_spend: 2]"
      )

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "done"}, calls: [90_000, 90_000], blocks: 3}
      ])

    [first] = ScriptedAgent.requests(script)
    refute first.halted
    assert events(loop, "overflow") == []
    assert [run] = runs(loop)
    assert run.state == :converged
  end

  @tag scenario: "coding-loop/FR-296/S3"
  test "a session resumed with an answer keeps its peak and its spend", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}})
    scr = "openspec/changes/c/scr/001-why.md"

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "wip", scr => "evidence"},
          calls: for(n <- [120_000, 120_000, 60_000], do: %{input: n, output: 0})
        },
        %{write: %{"lib/a.ex" => "a"}, calls: [%{input: 125_000, output: 0}]}
      ])

    assert [%{data: %{"peak" => 120_000, "spent" => 300_000}}] = events(loop, "turn")
    assert {:ok, :converged} = answer(root, loop, script)

    assert [_, %{data: %{"new_session" => false, "peak" => 125_000, "spent" => 425_000}}] =
             events(loop, "turn")
  end

  @tag scenario: "coding-loop/FR-296/S3"
  test "a resumed session whose calls stay under its old peak keeps that peak", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}})
    scr = "openspec/changes/c/scr/001-why.md"

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "wip", scr => "evidence"},
          calls: for(n <- [120_000, 120_000, 60_000], do: %{input: n, output: 0})
        },
        %{write: %{"lib/a.ex" => "a"}, calls: [%{input: 50_000, output: 0}]}
      ])

    assert {:ok, :converged} = answer(root, loop, script)

    assert [_, %{data: %{"new_session" => false, "peak" => 120_000, "spent" => 350_000}}] =
             events(loop, "turn")
  end

  test "an answer to a session at its total goes on in a new session from 0", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}},
        config: "[session_tokens: 100_000, session_spend: 2, repairs: 0]"
      )

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: List.duplicate(%{input: 90_000, output: 0}, 5)},
        %{write: %{"lib/a.ex" => "a"}, calls: [%{input: 50_000, output: 0}]}
      ])

    assert {:ok, :converged} = answer(root, loop, script)

    assert [_, %{data: %{"new_session" => true, "peak" => 50_000, "spent" => 50_000}}] =
             events(loop, "turn")
  end

  defp answer(root, loop, script) do
    [run] = runs(loop)

    Lagrange.Loop.Runner.answer(root, String.slice(run.id, 0, 8), "take a narrower step",
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _, _, _ -> check(d) end
    )
  end
end
