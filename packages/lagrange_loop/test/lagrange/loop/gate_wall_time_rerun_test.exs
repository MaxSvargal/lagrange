defmodule Lagrange.Loop.GateWallTimeRerunTest do
  # protects: coding-loop/FR-803, a gate stopped at its wall time is run again
  # unchanged nowhere: not as a seat output, and not by the next task's start
  # check; an answer to its ask lets the gate run once more.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Gate, Runner}

  @out """
  lane-gate: seat 1 of resher runs tree 5384a55d in lagrange-runs.slice as lagrange-lane-gate-resher-1
  Finished in 3424.9 seconds (1291.8s async, 2133.1s sync)
  Failed: 2 tests
  lane-gate: seat 1 of resher ran over its wall time of 3600 s; stopped
  """

  defp root!(dir, lines), do: repo!(dir, %{"c" => %{tasks: tasks(lines)}})

  # A check stopped at its wall once `lib/a.ex` is there, sending each run.
  defp stub(test) do
    fn d, _gate, _base, opts ->
      if File.exists?(Path.join(d, "lib/a.ex")) do
        send(test, {:checked, opts[:route]})
        Map.put(Gate.parse(@out, 124), :exit, 124)
      else
        check(d)
      end
    end
  end

  @tag scenario: "coding-loop/FR-803/S4"
  test "a stopped seat run is not run again here", %{dir: dir} do
    root = root!(dir, ["1.1 Edit `lib/a.ex`"])

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], check: stub(self()))

    assert_received {:checked, nil}
    refute_received {:checked, _}

    [run] = runs(loop)
    assert run.kind == "wall_time"
    assert [_one] = ScriptedAgent.requests(script)
    assert [%{data: data}] = events(loop, "verdict")
    assert data["environment"] == "wall_time"
  end

  @tag scenario: "coding-loop/FR-803/S4"
  test "a turn on the stopped tree meets the recorded stop and not the gate", %{dir: dir} do
    root = root!(dir, ["1.1 Edit `lib/a.ex`", "1.2 Edit `lib/b.ex`"])
    test = self()

    check = fn d, _gate, _base, _opts ->
      send(test, {:checked, Lagrange.Loop.Worktree.snapshot_tree(d)})
      Map.put(Gate.parse(@out, 124), :exit, 124)
    end

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{}, %{write: %{"lib/b.ex" => "b"}}], check: check)

    trees = for %{kind: "gate_run", data: d} <- events(loop), do: d["tree"]
    assert trees != []
    assert trees == Enum.uniq(trees)
    assert Enum.any?(events(loop, "check_reused"))
    assert Enum.all?(runs(loop), &(&1.kind == "wall_time"))
  end

  @tag scenario: "coding-loop/FR-803/S4"
  test "an answer lets the stopped gate run once more on the same tree", %{dir: dir} do
    root = root!(dir, ["1.1 Edit `lib/a.ex`"])

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}, %{}], check: stub(self()))

    assert_received {:checked, nil}
    [run] = runs(loop)

    assert {:ok, :converged} =
             Runner.answer(root, String.slice(run.id, 0, 8), "the wall is 7200 s now",
               agent: ScriptedAgent,
               agent_opts: [script: script],
               check: fn d, _, _, _ ->
                 send(self(), :ran)
                 check(d)
               end
             )

    assert_received :ran
  end
end
