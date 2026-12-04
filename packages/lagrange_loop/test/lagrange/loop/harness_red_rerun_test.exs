defmodule Lagrange.Loop.HarnessRedRerunTest do
  # protects: coding-loop/FR-1926 a red the gate classes harness runs once
  # more on the same tree instead of reaching the coder, a second one parks
  # with its cause, and a lint red still goes to the coder.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Inbox

  @timeouts """
    1) test reads the rows (ATest)
       test/a_test.exs:3
       ** (ExUnit.TimeoutError) test timed out after 60000ms.

    2) test writes the rows (BTest)
       test/b_test.exs:11
       ** (ExUnit.TimeoutError) test timed out after 60000ms.
  """

  @db """
    1) test reads the rows (ATest)
       test/a_test.exs:3
       ** (DBConnection.ConnectionError) connection not available and request was dropped from queue after 2000ms
  """

  # A host under its load budget, so a rerun waits for nothing.
  defp calm, do: [load: fn -> 0 end, budget: 1, sleep: fn _ -> :ok end]

  defp red(dir, name, text, step) do
    path = Path.join(dir, name)
    File.write!(path, text)

    %{
      passed: false,
      gaming: false,
      exit: 1,
      findings: [
        %{
          step: step,
          file: "test/a_test.exs",
          line: 3,
          message: "failed",
          fix: nil,
          owner: :agent
        }
      ],
      failing: [step],
      environment: nil,
      log: path
    }
  end

  # The checks in order once `lib/a.ex` is there, a green check before and after them.
  defp in_order(checks) do
    {:ok, pid} = Agent.start_link(fn -> checks end)

    fn d, _gate, _base, _opts ->
      next =
        File.exists?(Path.join(d, "lib/a.ex")) &&
          Agent.get_and_update(pid, fn
            [c | rest] -> {c, rest}
            [] -> {nil, []}
          end)

      next || check(d)
    end
  end

  defp root!(dir), do: repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})

  @tag scenario: "coding-loop/FR-1926/S1"
  test "a load-timeout red reruns once and goes on", %{dir: dir} do
    root = root!(dir)
    first = red(dir, "timeouts.log", @timeouts, "tests")

    {{:ok, outcome, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        check: in_order([first]),
        waits: calm()
      )

    assert outcome != :waiting
    assert [_one] = ScriptedAgent.requests(script)

    assert [%{data: %{"cause" => "load-timeouts", "try" => 1}}] =
             events(loop, "harness_retry")

    runs =
      loop
      |> events("gate_run")
      |> Enum.sort_by(& &1.seq)
      |> Enum.drop_while(&(&1.data["class"] != "harness"))
      |> Enum.take(2)

    assert [%{data: %{"class" => "harness"} = a}, %{data: %{"class" => "green"} = b}] = runs
    assert a["tree"] == b["tree"]
  end

  @tag scenario: "coding-loop/FR-1926/S2"
  test "a second harness red parks with its cause", %{dir: dir} do
    root = root!(dir)
    first = red(dir, "db-1.log", @db, "tests")
    second = red(dir, "db-2.log", @db, "tests")

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        check: in_order([first, second]),
        waits: calm()
      )

    assert [_one] = ScriptedAgent.requests(script)
    assert [run] = runs(loop)
    assert run.kind == "harness"
    assert run.ask =~ ~r/^harness:db: /

    assert [alert] =
             root |> Inbox.items() |> Enum.filter(&String.starts_with?(&1.key || "", "harness:"))

    assert alert.reason =~ first.log
    assert alert.reason =~ second.log
    assert [_one_retry] = events(loop, "harness_retry")
  end

  test "a repeated red whose network cause is only a log line goes to the coder", %{dir: dir} do
    root = root!(dir)
    log = "loop.rehearsal: rehearsal.txt is missing\nhex: econnrefused, using the cache\n"
    first = red(dir, "rehearsal-1.log", log, "loop.rehearsal")
    second = red(dir, "rehearsal-2.log", log, "loop.rehearsal")

    {{:ok, _outcome, loop}, script} =
      run_loop(
        root,
        ["c"],
        [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/a.ex" => "a fixed"}}],
        check: in_order([first, second]),
        waits: calm()
      )

    assert [_, _] = ScriptedAgent.requests(script)
    assert [_one_retry] = events(loop, "harness_retry")
    assert [%{data: %{"cause" => "network", "logs" => logs}}] = events(loop, "harness_owned")
    assert logs == [first.log, second.log]
    assert Enum.all?(runs(loop), &(&1.kind != "harness"))

    assert root |> Inbox.items() |> Enum.filter(&String.starts_with?(&1.key || "", "harness:")) ==
             []
  end

  @tag scenario: "coding-loop/FR-1926/S3"
  test "a lint red still goes to the coder", %{dir: dir} do
    root = root!(dir)
    lint = red(dir, "lint.log", "source_rules: 1 finding\n", "source_rules")

    {{:ok, _outcome, loop}, script} =
      run_loop(
        root,
        ["c"],
        [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/a.ex" => "a fixed"}}],
        check: in_order([lint]),
        waits: calm()
      )

    assert [_, _] = ScriptedAgent.requests(script)
    assert events(loop, "harness_retry") == []

    assert Enum.any?(
             events(loop, "gate_run"),
             &(&1.data["class"] == "lint" and &1.data["cause"] == "source_rules")
           )
  end
end
