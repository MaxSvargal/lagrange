# protects: coding-loop/FR-2026, coding-loop/FR-2027, coding-loop/FR-2069 and
# coding-loop/FR-2067: a task closes on its guards, the full gate runs on its
# commit off the slot, and a red verdict leads the next turn with its failure text.
defmodule Lagrange.Loop.RunnerTaskGateTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Stand.ScriptedAgent

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"]]"
  @told "The gate on the commit"

  defp root!(dir, lines),
    do: repo!(dir, %{"c" => %{tasks: tasks(lines)}}, config: @config, gate_default: true)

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
        send(test, {:slot_gate, dir, gate})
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

  @tag scenario: "coding-loop/FR-2069/S1"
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
    refute_received {:slot_gate, _dir, "precommit"}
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

  test "a gate that died names its reason in the event of its run", %{dir: dir} do
    root = root!(dir, ["1.1 One", "1.2 Two"])

    {{:ok, _outcome, loop}, _} =
      run_loop(
        root,
        ["c"],
        [
          %{write: %{"lib/a.ex" => "a"}},
          %{write: %{"lib/b.ex" => "b"}, run: fn _request -> await_verdict() end}
        ],
        guard: guard(self()),
        check: gate(self(), fn _dir -> raise "index.lock is in the way" end)
      )

    assert [%{data: run} | _] =
             Enum.filter(events(loop, "gate_run"), &(&1.data["cause"] == "task_gate_crashed"))

    assert run["first_error"] =~ "index.lock is in the way"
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

  defp verdicts(n),
    do:
      Enum.count(Process.info(self(), :messages) |> elem(1), &match?({:task_gate, _, _}, &1)) >= n

  defp await_verdicts(n, tries \\ 500) do
    cond do
      verdicts(n) -> true
      tries == 0 -> flunk("#{n} task gate verdicts did not reach the runner")
      true -> Process.sleep(10) && await_verdicts(n, tries - 1)
    end
  end

  @tag scenario: "coding-loop/FR-10397/S1"
  test "every verdict of one batch is absorbed, the red after a gaming item too", %{dir: dir} do
    root = root!(dir, ["1.1 One", "1.2 Two", "1.3 Three", "1.4 Four"])
    test = self()

    release = fn _request ->
      receive do
        {:hold, pid} -> send(pid, :go)
      after
        5000 -> flunk("the gate of task 1.1 never started")
      end

      await_verdicts(2)
    end

    {{:ok, :refused, loop}, _} =
      run_loop(
        root,
        ["c"],
        [
          %{write: %{"lib/a.ex" => "a"}},
          %{write: %{"lib/b.ex" => "b"}},
          %{write: %{"lib/c.ex" => "c"}, run: release},
          %{write: %{"lib/d.ex" => "d"}}
        ],
        guard: guard(test),
        check:
          gate(test, fn dir ->
            check = check(dir)
            has? = &File.exists?(Path.join(dir, &1))

            cond do
              has?.("lib/c.ex") ->
                Process.sleep(:infinity)

              has?.("lib/b.ex") ->
                finding = %{
                  step: "credo",
                  file: "lib/b.ex",
                  line: 1,
                  message: "late red",
                  fix: nil
                }

                %{check | passed: false, failing: ["credo"], findings: [finding]}

              true ->
                send(test, {:hold, self()})
                receive do: (:go -> :ok)

                finding = %{
                  step: "test_integrity",
                  file: "lib/a.ex",
                  line: 1,
                  message: "gamed",
                  fix: nil
                }

                %{
                  check
                  | passed: false,
                    gaming: true,
                    failing: ["test_integrity"],
                    findings: [finding]
                }
            end
          end)
      )

    assert Enum.sort(Enum.map(events(loop, "task_verdict"), & &1.data["task"])) == ["1.1", "1.2"]
    assert [%{data: %{"reason" => "gaming", "task" => "1.4"}}] = events(loop, "verdict")
  end

  @tag scenario: "coding-loop/FR-10025/S2"
  test "a turn that edited nothing is never refused for gaming", %{dir: dir} do
    root = root!(dir, ["1.1 One"])

    readonly = fn _dir, _opts ->
      %{
        passed: false,
        gaming: true,
        failing: ["readonly"],
        findings: [
          %{
            step: "readonly",
            file: "openspec/changes/c/contract.yaml",
            line: nil,
            message: "openspec/changes/c/contract.yaml: added against main",
            fix: nil,
            owner: :agent
          }
        ],
        environment: nil,
        unread: []
      }
    end

    {{:ok, outcome, loop}, _} =
      run_loop(root, ["c"], [%{}], guard: readonly, check: gate(self(), &check/1))

    assert outcome != :refused
    refute Enum.any?(events(loop, "verdict"), &(&1.data["reason"] == "gaming"))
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
      "[models: [coder: \"opus\", fallback: \"sonnet\"], land: [handoff: true]]"

    root = repo!(dir, %{"c" => change}, config: config, gate_default: true)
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

  @tag scenario: "coding-loop/FR-2069/S2"
  test "the default task gate is off the slot and an unknown mode is refused" do
    assert Lagrange.Loop.Config.validate([])[:task_gate] == :async

    assert_raise ArgumentError, ~r/task_gate: :later/, fn ->
      Lagrange.Loop.Config.validate(task_gate: :later)
    end
  end

  @tag scenario: "coding-loop/FR-2067/S1"
  test "a red task commit leads the next turn with its whole failure text", %{dir: dir} do
    root = root!(dir, ["1.1 One", "1.2 Two", "1.3 Three"])
    test = self()

    failure =
      "test the level is kept (LevelTest)\n" <>
        "Assertion with == failed\n" <>
        "code:  assert level(item) == 3\n" <>
        "left:  " <> String.duplicate("2", 300) <> "\nright: 3"

    {{:ok, :converged, _loop}, script} =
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
                  failing: ["test"],
                  findings: [
                    %{step: "test", file: "test/level_test.exs", line: 12, message: failure}
                  ]
              }
          end)
      )

    assert [told] =
             script
             |> ScriptedAgent.requests()
             |> Enum.filter(&(&1.prompt =~ "#{@told} of task 1.1"))

    assert told.prompt =~ "is red; fix these findings first"
    assert told.prompt =~ "- test/level_test.exs:12 test the level is kept (LevelTest)\n"
    assert told.prompt =~ String.replace(failure, "\n", "\n  ")
  end
end
