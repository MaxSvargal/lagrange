defmodule Lagrange.Loop.GateLogTest do
  # protects: a gate run keeps its whole output in a file outside the
  # worktree, a message that cites a failed gate shows the output's tail,
  # and each run is one gate_run event.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Finish, Gate, Log}

  defp gate!(dir, body) do
    path = Path.join(dir, "gate.sh")
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
    path
  end

  @tag scenario: "coding-loop/FR-263/S1"
  test "a failed gate's output outlives its worktree", %{dir: dir} do
    gate = gate!(dir, "echo 'boom: the real reason' >&2\nexit 1\n")
    wt = Path.join(dir, "wt")
    File.mkdir_p!(wt)
    System.cmd("git", ["init", "-q", "-b", "main"], cd: wt)
    logs = Path.join(dir, "gates")

    check =
      Gate.check(wt, "prepush", "main", command: [gate], run: "abcdef0123456789", log_dir: logs)

    File.rm_rf!(wt)

    assert is_binary(check.log)
    refute String.starts_with?(check.log, wt)
    assert String.starts_with?(Path.basename(check.log), "abcdef01-prepush-")
    assert File.read!(check.log) =~ "boom: the real reason"
  end

  @tag scenario: "coding-loop/FR-263/S2"
  test "a repeat run keeps the first log", %{dir: dir} do
    wt = Path.join(dir, "wt")
    File.mkdir_p!(wt)
    System.cmd("git", ["init", "-q", "-b", "main"], cd: wt)
    logs = Path.join(dir, "gates")
    opts = [run: "abcdef0123456789", log_dir: logs]

    one = Gate.check(wt, "g", "main", [command: [gate!(dir, "echo first\n")]] ++ opts)
    two = Gate.check(wt, "g", "main", [command: [gate!(dir, "echo second\n")]] ++ opts)

    assert one.log != two.log
    assert File.read!(one.log) =~ "first"
    assert File.read!(two.log) =~ "second"
  end

  @tag scenario: "coding-loop/FR-264/S1"
  test "a gate that parsed nothing shows the last 20 lines and names its log", %{dir: dir} do
    gate = gate!(dir, "i=1
while [ $i -le 30 ]; do echo \"line $i\"; i=$((i+1)); done
exit 1\n")
    wt = Path.join(dir, "wt")
    File.mkdir_p!(wt)
    System.cmd("git", ["init", "-q", "-b", "main"], cd: wt)

    check = Gate.check(wt, "prepush", "main", command: [gate], log_dir: Path.join(dir, "gates"))

    [finding] = check.findings
    assert finding.message =~ "line 30"
    assert finding.message =~ "line 11"
    refute finding.message =~ "line 10\n"
    assert Finish.place(finding) =~ check.log
  end

  @tag scenario: "coding-loop/FR-264/S2"
  test "a park for a red task gate names the gate's log", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: "[repairs: 0]")

    red = fn d, _g, _b, _o ->
      Map.merge(check(d), %{
        passed: false,
        failing: ["format"],
        findings: [
          %{
            step: "format",
            file: "lib/a.ex",
            line: 1,
            message: "RED",
            fix: nil,
            log: "/logs/red.log"
          }
        ],
        log: "/logs/red.log"
      })
    end

    steps = for n <- 1..4, do: %{write: %{"lib/a.ex" => "RED #{n}"}}
    {{:ok, :waiting, loop}, _script} = run_loop(root, ["c"], steps, check: red)

    parked = Enum.find(runs(loop), &(&1.state == :waiting))
    assert parked.ask =~ "/logs/red.log"
  end

  @tag scenario: "coding-loop/FR-265/S1"
  test "the log shows each gate run as an event", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "RED"}}, %{write: %{"lib/a.ex" => "a"}}])

    runs = events(loop, "gate_run")
    exits = Enum.map(runs, & &1.data["exit"])

    assert Enum.any?(exits, &(&1 != 0))
    assert List.last(exits) == 0

    for r <- runs, key <- ~w(gate duration_ms log), do: assert(Map.has_key?(r.data, key))

    {:ok, text} = Log.text(root)
    assert text =~ "gate_run"
  end
end
