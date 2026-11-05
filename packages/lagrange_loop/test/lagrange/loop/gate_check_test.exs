defmodule Lagrange.Loop.GateCheckTest do
  # protects: the run's check reads the gate's --json lines with
  # GATEHOUSE_ACTOR=agent, carries only file, line, message and the step's
  # fix to the coder, and a failing gaming step refuses the run.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Gate, Runner}

  @gate """
  #!/bin/sh
  echo "$GATEHOUSE_ACTOR|$GATEHOUSE_LOOP|$*" >> "$(dirname "$0")/gate.log"
  gaming=$(grep -rl GAMING test 2>/dev/null | head -1)
  if [ -n "$gaming" ]; then
    echo '{"name":"test_integrity","status":"failed","findings":[{"file":"'"$gaming"'","line":4,"message":"assertions removed"}],"fix":null}'
    exit 1
  fi
  red=$(grep -rl RED lib 2>/dev/null | head -1)
  if [ -n "$red" ]; then
    echo '{"name":"format","status":"failed","findings":[{"file":"'"$red"'","line":3,"message":"not formatted"}],"fix":"mix format"}'
    exit 1
  fi
  echo '{"name":"format","status":"passed","findings":[]}'
  """

  defp gate!(dir) do
    path = Path.join(dir, "gate.sh")
    File.write!(path, @gate)
    File.chmod!(path, 0o755)
    path
  end

  defp gated(gate),
    do: [check: fn dir, name, base -> Gate.check(dir, name, base, command: [gate]) end]

  @tag scenario: "coding-loop/FR-003/S1"
  test "a failing step reaches the repair as file, line, message and fix, never as the gate's command",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    gate = gate!(dir)

    {{:ok, :converged, _}, script} =
      run_loop(
        root,
        ["c"],
        [%{write: %{"lib/a.ex" => "RED"}}, %{write: %{"lib/a.ex" => "a"}}],
        gated(gate)
      )

    [first, repair] = ScriptedAgent.requests(script)
    assert repair.prompt =~ "- lib/a.ex:3 not formatted (fix: mix format)"

    for r <- [first, repair] do
      refute r.prompt =~ "gatehouse.run"
      refute r.prompt =~ "--json"
    end

    log = File.read!(Path.join(dir, "gate.log"))
    assert log =~ "agent|1|precommit --base main --json"
  end

  @tag scenario: "coding-loop/FR-003/S2"
  test "a diff that removes assertions fails the check and the loop is refused for gaming",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}})
    gate = gate!(dir)

    {{:ok, :refused, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"test/a_test.exs" => "GAMING"}}], gated(gate))

    assert Runner.exit_code(:refused) == 16
    assert length(ScriptedAgent.requests(script)) == 1
    assert Enum.map(runs(loop), &{&1.task, &1.state}) == [{"1.1", :refused}]
    [verdict] = events(loop, "verdict")
    assert verdict.data["verdict"] == "refused"
  end
end
