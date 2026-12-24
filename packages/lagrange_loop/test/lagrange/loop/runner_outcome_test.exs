defmodule Lagrange.Loop.RunnerOutcomeTest do
  # protects: coding-loop/FR-527 a gate run classed harness counts as harness
  # hours in the day's gate spend, as the gate time report counts it.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{GateClass, Runner, Status}
  alias Lagrange.Loop.Store.Loop

  defp stopped(dir) do
    log = Path.join(dir, "stopped.log")
    File.write!(log, "running precommit\n")

    %{
      passed: false,
      gaming: false,
      exit: 124,
      findings: [%{step: "precommit", file: nil, line: nil, message: "stopped", fix: nil}],
      failing: ["precommit"],
      environment: nil,
      duration_ms: 3_600_000,
      log: log
    }
  end

  @tag scenario: "coding-loop/FR-527/S4"
  test "a harness-class red is a harness outcome in the spend and the gate time report",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    check = stopped(dir)
    assert Runner.outcome(check, 124) == "harness"

    {_result, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}, %{}, %{}],
        check: fn d, _gate, _base, _opts ->
          if File.exists?(Path.join(d, "lib/a.ex")), do: check, else: check(d)
        end
      )

    [loop] = Loop |> Ash.Query.for_read(:in_repo, %{repo_root: root}) |> Ash.read!()
    runs = events(loop, "gate_run")
    stopped = Enum.filter(runs, &(&1.data["exit"] == 124))
    assert [_ | _] = stopped

    assert Enum.all?(
             stopped,
             &(&1.data["outcome"] == "harness" and &1.data["class"] == "harness")
           )

    hours = length(stopped) * 1.0
    spend = Status.gate_spend(runs)
    assert spend["outcomes"]["harness"]["wall_ms"] == length(stopped) * 3_600_000

    assert [%{"hours" => %{"harness" => ^hours}}] =
             GateClass.report(root, 1, DateTime.utc_now())["days"]
  end

  test "a red its log and steps give to the coder stays the coder's" do
    red = %{passed: false, findings: [%{step: "format", owner: :agent}], failing: ["format"]}
    assert Runner.outcome(red, 1) == "red_agent"
    assert Runner.outcome(Map.put(red, :log, "/nonexistent/gate.log"), 1) == "red_agent"
  end
end
