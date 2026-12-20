# protects: coding-loop/FR-2145, coding-loop/FR-2146 and coding-loop/FR-2147: with
# `task_gate: :end` a task commit runs its guards and Verify tests only, one end
# gate judges the head, and a head that stays red is not handed to landing.
defmodule Lagrange.Loop.GateOnceTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Stand.ScriptedAgent

  @config "[task_gate: :end, models: [coder: \"opus\", fallback: \"sonnet\"], repairs: 2]"

  defp fixture(dir, lines) do
    repo!(dir, %{"c" => planned("status: approved\n", %{tasks: tasks(lines)})},
      config: @config,
      gate_default: true,
      files: %{"lib/c1.ex" => "ok\n"}
    )
  end

  defp green(dir), do: %{check(dir) | passed: true, findings: [], failing: []}

  defp guard(_dir_opts), do: fn dir, _opts -> green(dir) end

  defp red(step, message),
    do: %{
      step: step,
      file: "lib/c1.ex",
      line: 1,
      message: message,
      fix: "fix it",
      owner: :agent
    }

  defp verify(test, answer) do
    fn dir, task, _opts ->
      send(test, {:verify, task.id})
      answer.(dir, task)
    end
  end

  # Every gate call is told to the test; `end_answer.(n, dir)` answers the nth end gate.
  defp gate(test, end_answer) do
    counter = :counters.new(1, [])

    fn dir, gate, _base, _opts ->
      send(test, {:gate, gate})

      if gate == "prepush" do
        :counters.add(counter, 1, 1)
        end_answer.(:counters.get(counter, 1), check(dir))
      else
        check(dir)
      end
    end
  end

  defp gates(acc \\ []) do
    receive do
      {:gate, gate} -> gates([gate | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp redden(c, found),
    do: Map.merge(c, %{passed: false, findings: found, failing: Enum.map(found, & &1.step)})

  @tag scenario: "coding-loop/FR-2145/S1"
  @tag scenario: "coding-loop/FR-2146/S1"
  test "a task commit starts no full gate and the end gate runs once", %{dir: dir} do
    test = self()

    {{:ok, _outcome, loop}, _} =
      run_loop(
        fixture(dir, ["1.1 One `lib/c1.ex`", "1.2 Two"]),
        ["c"],
        [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}],
        review: [verdict("pass")],
        guard: guard(nil),
        verify: verify(test, fn dir, _task -> green(dir) end),
        check: gate(test, fn _n, c -> c end)
      )

    assert Enum.map(events(loop, "closed"), & &1.data["task"]) -- ["finish-1"] == ["1.1", "1.2"]
    assert events(loop, "task_gate_started") == []
    assert_received {:verify, "1.1"}
    assert_received {:verify, "1.2"}
    assert Enum.filter(gates(), &(&1 == "precommit")) == []
    assert length(events(loop, "finish_gate")) == 1
  end

  @tag scenario: "coding-loop/FR-2145/S2"
  test "a red Verify is repaired with its failing output", %{dir: dir} do
    test = self()
    first = :counters.new(1, [])

    answer = fn dir, _task ->
      :counters.add(first, 1, 1)

      if :counters.get(first, 1) == 1,
        do:
          redden(green(dir), [
            %{red("verify", "mix test fails on lib/c1.ex") | file: nil, line: nil}
          ]),
        else: green(dir)
    end

    {{:ok, _outcome, _loop}, script} =
      run_loop(
        fixture(dir, ["1.1 One"]),
        ["c"],
        [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}],
        review: [verdict("pass")],
        guard: guard(nil),
        verify: verify(test, answer),
        check: gate(test, fn _n, c -> c end)
      )

    assert [repair] =
             Enum.filter(
               ScriptedAgent.requests(script),
               &(&1.prompt =~ "mix test fails on lib/c1.ex")
             )

    assert repair.prompt =~ "mix test"
  end

  @tag scenario: "coding-loop/FR-2146/S2"
  test "all end gate findings reach the coder in one fix turn", %{dir: dir} do
    test = self()

    answer = fn
      1, c -> redden(c, [red("format", "not formatted"), red("credo", "a long function")])
      _n, c -> c
    end

    {{:ok, _outcome, loop}, script} =
      run_loop(
        fixture(dir, ["1.1 One"]),
        ["c"],
        [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}],
        review: [verdict("pass")],
        guard: guard(nil),
        verify: verify(test, fn dir, _task -> green(dir) end),
        check: gate(test, answer)
      )

    assert [fix] =
             Enum.filter(ScriptedAgent.requests(script), &(&1.prompt =~ "not formatted"))

    assert fix.prompt =~ "a long function"
    assert length(events(loop, "repair")) == 1

    assert [%{data: %{"passed" => false}}, %{data: %{"passed" => true}}] =
             events(loop, "finish_gate")
  end

  @tag scenario: "coding-loop/FR-2147/S1"
  test "a head whose end gate stays red is not handed to landing", %{dir: dir} do
    test = self()

    {{:ok, outcome, loop}, _} =
      run_loop(
        fixture(dir, ["1.1 One"]),
        ["c"],
        [
          %{write: %{"lib/a.ex" => "a"}},
          %{write: %{"lib/b.ex" => "b"}},
          %{write: %{"lib/c.ex" => "c"}}
        ],
        review: [verdict("pass")],
        guard: guard(nil),
        verify: verify(test, fn dir, _task -> green(dir) end),
        check: gate(test, fn _n, c -> redden(c, [red("credo", "still red")]) end)
      )

    refute outcome == :converged
    assert events(loop, "land_queued") == []
  end
end
