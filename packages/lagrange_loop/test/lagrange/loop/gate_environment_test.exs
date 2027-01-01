defmodule Lagrange.Loop.GateEnvironmentTest do
  # protects: a gate run that ended `environment` (exit 75) is read as the
  # machine's fault: the check carries the kind and no finding, and the
  # runner waits on it instead of repairing a disk.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Gate, Verdict}

  @gate """
  #!/bin/sh
  echo '{"name":"compile","status":"environment","kind":"disk","findings":[{"file":null,"line":null,"message":"no space left on device"}],"fix":"edit x"}'
  exit 75
  """

  defp gate!(dir) do
    path = Path.join(dir, "gate.sh")
    File.write!(path, @gate)
    File.chmod!(path, 0o755)
    path
  end

  @tag scenario: "testing/FR-1059/S6"
  test "a run that ends environment parses to the kind and no finding" do
    out =
      ~s({"name":"compile","status":"environment","kind":"disk","findings":[{"message":"no space"}]}\n)

    assert %{environment: :disk, findings: [], passed: false, failing: []} = Gate.parse(out, 75)

    assert %{environment: :unknown, findings: []} = Gate.parse("", 75)
  end

  @tag scenario: "coding-loop/FR-10398/S5"
  test "a run the host ended for memory is run again, whatever it printed before" do
    out =
      ~s({"name":"format","status":"failed","findings":[{"file":"lib/a.ex","line":1,"message":"x"}]}\n) <>
        "the test template does not build at priv/repo/migrations/1_a.exs: killed\n" <>
        "lane-gate: seat 2 of demo ended for memory, peak 9000 MB, limit 47104 MB of " <>
        "lagrange-runs.slice; no verdict, run it again\n"

    assert %{environment: :harness, findings: [], passed: false} = Gate.parse(out, 75)
    assert Verdict.classify(%{exit: 75, log: out}) == {:harness, "oom-137"}
  end

  # testing/FR-1230: a check that a build race crashed before any step is the
  # machine's, as a step that ended `environment` is.
  @tag scenario: "testing/FR-1059/S6"
  test "a check a build race crashed ends build_race, with no finding" do
    crashed =
      "** (File.Error) could not write to file " <>
        ~s("/w/_build/dev/lib/lagrange_workspace/consolidated/Elixir.Enumerable.beam": ) <>
        "no such file or directory\n"

    assert %{environment: :build_race, findings: [], passed: false} = Gate.parse(crashed, 1)

    named = ~s({"name":"affected","status":"environment","kind":"build race","findings":[]}\n)
    assert %{environment: :build_race} = Gate.parse(named, 75)

    failed =
      ~s({"name":"affected","status":"failed","findings":[{"message":"x"}]}\n) <> crashed

    assert %{environment: nil, findings: [%{step: "affected"}]} = Gate.parse(failed, 1)
  end

  @tag scenario: "testing/FR-1059/S6"
  test "a plain failure still reaches the coder as a finding" do
    assert %{environment: nil, findings: [%{step: "compile"}]} =
             Gate.parse("== Compilation error in file lib/a.ex ==\n", 1)
  end

  @tag scenario: "testing/FR-1059/S6"
  test "a printed environment line is not a machine failure" do
    printed = "environment: docker, the daemon is down\n"

    assert %{environment: :harness, findings: []} = Gate.parse(printed, 1)
    assert %{environment: :unknown} = Gate.parse(printed, 75)
  end

  @tag scenario: "testing/FR-1059/S6"
  test "code failures printed beside an environment step stay findings" do
    out =
      ~s({"name":"format","status":"failed","findings":[{"file":"lib/a.ex","line":1,"message":"not formatted"}],"fix":"mix format"}\n) <>
        ~s({"name":"compile","status":"environment","kind":"disk","findings":[]}\n)

    assert %{environment: :disk, findings: [%{file: "lib/a.ex"}]} = Gate.parse(out, 75)
  end

  @tag scenario: "testing/FR-1059/S6"
  test "the check script's 75 reaches the check as the kind", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    check = Gate.check(root, "precommit", "main", command: [gate!(dir)])

    assert %{environment: :disk, findings: [], passed: false} = check
  end

  @tag scenario: "testing/FR-1059/S6"
  test "the runner parks the task waiting, with no repair and no restart", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    gate = gate!(dir)

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        check: fn d, g, b, o -> Gate.check(d, g, b, o ++ [command: [gate]]) end
      )

    assert events(loop, "repair") == []
    assert events(loop, "restart") == []
    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "disk"
  end
end
