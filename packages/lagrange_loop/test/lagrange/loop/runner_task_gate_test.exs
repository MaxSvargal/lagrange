# protects: coding-loop/FR-2026 and coding-loop/FR-2027, under
# `loop: [task_gate: :async]` a task closes on its guards, the full gate runs
# on its commit off the slot, and a red verdict reaches the next turn.
defmodule Lagrange.Loop.RunnerTaskGateTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Test.ScriptedAgent

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"], task_gate: :async]"
  @told "The gate on the commit"

  defp root!(dir, lines), do: repo!(dir, %{"c" => %{tasks: tasks(lines)}}, config: @config)

  defp snapshot?(dir), do: String.contains?(Path.basename(dir), ".gate-")

  defp guard(test) do
    fn dir, _opts ->
      send(test, {:guard, dir})
      check = check(dir)
      if check.gaming, do: check, else: %{check | passed: true, findings: [], failing: []}
    end
  end

  # The gate on a snapshot answers with `answer`; any other gate is the case's own.
  defp gate(test, answer) do
    fn dir, gate, _base, _opts ->
      if snapshot?(dir) do
        send(test, {:snapshot_gate, dir, gate})
        answer.(dir)
      else
        check(dir)
      end
    end
  end

  defp arrived? do
    {:messages, messages} = Process.info(self(), :messages)
    Enum.any?(messages, &match?({:task_gate, _job, _check}, &1))
  end

  defp await_verdict(n \\ 500) do
    cond do
      arrived?() -> :ok
      n == 0 -> flunk("no task gate verdict reached the runner")
      true -> Process.sleep(10) && await_verdict(n - 1)
    end
  end

  test "a task closes on its guards and the next turn starts while its gate runs", %{dir: dir} do
    root = root!(dir, ["1.1 One", "1.2 Two"])
    test = self()

    {{:ok, :converged, loop}, _} =
      run_loop(
        root,
        ["c"],
        [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}],
        guard: guard(test),
        check: gate(test, fn _dir -> Process.sleep(:infinity) end)
      )

    assert Enum.map(events(loop, "closed"), & &1.data["task"]) == ["1.1", "1.2"]
    assert Enum.map(events(loop, "task_gate_started"), & &1.data["task"]) == ["1.1", "1.2"]
    assert Enum.all?(events(loop, "check"), & &1.data["front"])
    assert events(loop, "task_verdict") == []
    assert [%{data: %{"pending" => pending}}] = events(loop, "task_gate_stopped")
    assert "c:1.1" in pending or "c:1.2" in pending
    assert_received {:snapshot_gate, _dir, "precommit"}
    assert_received {:guard, _}
  end

  test "a red gate on a task commit reaches the next turn of its change", %{dir: dir} do
    root = root!(dir, ["1.1 One", "1.2 Two", "1.3 Three"])
    test = self()

    {{:ok, :converged, loop}, script} =
      run_loop(
        root,
        ["c"],
        [
          %{write: %{"lib/a.ex" => "a"}},
          %{write: %{"lib/b.ex" => "b"}, run: &(&1.prompt =~ @told or await_verdict())},
          %{write: %{"lib/c.ex" => "c"}}
        ],
        guard: guard(test),
        check:
          gate(test, fn dir ->
            red = check(dir)

            if File.exists?(Path.join(dir, "lib/b.ex")),
              do: red,
              else: %{
                red
                | passed: false,
                  failing: ["credo"],
                  findings: [
                    %{
                      step: "credo",
                      file: "lib/a.ex",
                      line: 1,
                      message: "a red only the full gate sees",
                      fix: "split the function"
                    }
                  ]
              }
          end)
      )

    [one | later] = ScriptedAgent.requests(script)
    refute one.prompt =~ @told
    assert [told] = Enum.filter(later, &(&1.prompt =~ "#{@told} of task 1.1"))
    assert told.prompt =~ "lib/a.ex:1 a red only the full gate sees (fix: split the function)"

    assert [%{data: verdict} | _] = events(loop, "task_verdict")
    assert verdict["task"] == "1.1"
    assert verdict["outcome"] != "green"
    assert Enum.map(events(loop, "closed"), & &1.data["task"]) == ["1.1", "1.2", "1.3"]
  end

  test "a gaming turn is refused by the guards in front", %{dir: dir} do
    root = root!(dir, ["1.1 One"])
    test = self()

    {{:ok, :refused, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"test/a_test.exs" => "GAMING"}}],
        guard: guard(test),
        check: gate(test, fn dir -> check(dir) end)
      )

    assert [%{data: %{"verdict" => "refused", "reason" => "gaming"}}] = events(loop, "verdict")
    assert events(loop, "closed") == []
    assert events(loop, "task_gate_started") == []
  end

  test "the hand-off of a change names the task gate still running and never waits for it", %{
    dir: dir
  } do
    req = "x/FR-#{200 + 1}"

    spec = """
    ## ADDED Requirements

    ### Requirement: `#{req}` - a level

    The app SHALL keep a level.

    #### Scenario: kept {##{req}/S1}
    - **WHEN** an item is saved
    - **THEN** its level is kept
    """

    change =
      planned("status: approved\n", %{
        tasks: tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]),
        spec: spec,
        radius: "coupled"
      })

    config =
      "[models: [coder: \"opus\", fallback: \"sonnet\"], land: [handoff: true], task_gate: :async]"

    root = repo!(dir, %{"c" => change}, config: config)
    test = self()

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok 1"}}],
        review: [verdict("pass")],
        guard: guard(test),
        check: gate(test, fn _dir -> Process.sleep(:infinity) end)
      )

    assert [%{data: queued}] = events(loop, "land_queued")
    assert queued["task_gates"] == %{"red" => [], "pending" => ["1.1"]}
  end

  test "the old path stays the default", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    test = self()

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], guard: guard(test))

    assert events(loop, "task_gate_started") == []
    refute Enum.any?(events(loop, "check"), & &1.data["front"])
    refute_received {:guard, _}
  end
end
