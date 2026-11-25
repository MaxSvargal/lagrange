defmodule Lagrange.Loop.GateWallTimeTest do
  # protects: coding-loop/FR-803, a gate stopped at its wall time is judged by
  # its stop: its kind, the test result before it and an ask that names both.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Gate

  # The tail of 6518486f-precommit-5384a55-3.log of 2026-11-23, cut to its
  # first, result, noise and stop lines.
  @route "route mix precommit: local 379867.fornex.cloud 197 s (0 held, 1 queued, 1 heavy seats, " <>
           "197 s median of 5 history, load 30.14/24); check-178 219 s + transport 2 s = 221 s " <>
           "(1 held, 0 queued, 3 heavy seats, 219 s median of 5 history, load 3.1/48) -> check-178"
  @seat "lane-gate: seat 1 of resher runs tree 5384a55d in lagrange-runs.slice as lagrange-lane-gate-resher-1"
  @result """
  Running ExUnit with seed: 865528, max_cases: 8
  Finished in 3424.9 seconds (1291.8s async, 2133.1s sync)

  Result: 4688/4754 passed (8/8 doctests, 130/131 properties, 4550/4615 tests), 375 excluded
  Failed: 1 property, 65 tests
  """
  @noise """
  10:11:43.838 [error] Process #PID<0.138982.0> raised an exception
  ** (ArgumentError) errors were found at the given arguments:
      (stdlib 8.1.1) :ets.insert(ExUnit.Server, {#PID<0.138982.0>, nil, []})
  Failed: 9 tests
  """
  @stop "lane-gate: seat 1 of resher ran over its wall time of 3600 s; stopped\n"

  defp stopped(result \\ @result <> String.replace(@noise, "Failed: 9 tests\n", "")),
    do: Enum.join([@route, @seat, result <> @stop], "\n")

  @tag scenario: "coding-loop/FR-803/S1"
  test "a seat run stopped after its result is a wall time with that result" do
    check = Gate.parse(stopped(), 124)

    assert %{environment: :wall_time, passed: false} = check
    assert [%{step: "tests", message: "Failed: 1 property, 65 tests"}] = check.findings
    assert String.ends_with?(check.tail, "Failed: 1 property, 65 tests")
    refute check.tail =~ "ExUnit.Server"
  end

  @tag scenario: "coding-loop/FR-803/S1"
  test "the run parks with an ask that names the wall, the test time, the route and the count", %{
    dir: dir
  } do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})

    check = fn d, _gate, _base, _opts ->
      if File.exists?(Path.join(d, "lib/a.ex")), do: Gate.parse(stopped(), 124), else: check(d)
    end

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], check: check)

    [run] = runs(loop)
    assert run.kind == "wall_time"
    for named <- ["3600 s", "3424.9", "219 s", "65"], do: assert(run.ask =~ named, named)
    refute run.ask =~ "ExUnit.Server"
    refute run.ask =~ "harness"
  end

  @tag scenario: "coding-loop/FR-803/S1"
  test "a run the route sent here names the local prediction" do
    local = String.replace_suffix(@route, "-> check-178", "-> local")
    assert %{stop: %{route: "197 s"}} = Gate.parse(local <> "\n" <> @result <> @stop, 124)
    assert %{stop: %{route: nil}} = Gate.parse(@result <> @stop, 124)
  end

  @tag scenario: "coding-loop/FR-803/S2"
  test "the stop line decides with another status" do
    assert %{environment: :wall_time, stop: %{wall: 3600}} = Gate.parse(stopped(), 1)
  end

  @tag scenario: "coding-loop/FR-803/S2"
  test "the stop wins over a step line and a summary line before it" do
    step = ~s({"name":"credo","status":"failed","owner":"agent","findings":[{"message":"m"}]}\n)
    summary = "** (Mix) precommit: 1 failed, 0 skipped: credo\n"

    assert %{environment: :wall_time, findings: [%{step: "tests"}]} =
             Gate.parse(stopped(step <> @result <> summary), 1)
  end

  @tag scenario: "coding-loop/FR-803/S2"
  test "a recorded seat log with no result line is a wall time and not a seat output" do
    out = File.read!(Path.expand("../../fixtures/loop/gates/seat_output_wall_time.txt", __DIR__))
    assert %{environment: :wall_time, stop: %{wall: 3600}} = Gate.parse(out, 1)
  end

  @tag scenario: "coding-loop/FR-803/S3"
  test "a stop with no test result says so" do
    check = Gate.parse("Compiling 3 files (.ex)\n", 124)

    assert %{environment: :wall_time} = check
    assert [%{step: "tests", message: "no test result before the stop"}] = check.findings
  end

  @tag scenario: "coding-loop/FR-803/S1"
  test "an ExUnit summary of failures is a result line" do
    out = "Finished in 12.0 seconds\n12 tests, 3 failures\n" <> @stop
    assert [%{message: "12 tests, 3 failures"}] = Gate.parse(out, 124).findings
  end

  @tag scenario: "coding-loop/FR-803/S1"
  test "a routed seat run carries the route's prediction", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})
    gate = Path.join(dir, "gate.sh")
    File.write!(gate, "#!/bin/sh\ncat <<'EOF'\n#{stopped()}EOF\nexit 124\n")
    File.chmod!(gate, 0o755)

    check =
      Gate.check(root, "precommit", "main", command: [gate], log_dir: Path.join(dir, "logs"))

    assert %{environment: :wall_time, exit: 124, stop: %{route: "219 s"}} = check
    assert File.read!(check.log) =~ "ExUnit.Server"
  end
end
