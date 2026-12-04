# protects: coding-loop/FR-2018, only the runner's own prepush holds the grant: its gate run sets
# GATEHOUSE_PREPUSH_BY and an agent turn never inherits it
defmodule Lagrange.Loop.PrepushGrantTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Gate
  alias Lagrange.Loop.Agent.Cli

  @stream """
  echo '{"type":"assistant","session_id":"s1","message":{"id":"m1","usage":{"input_tokens":1000,"output_tokens":10},"content":[{"type":"tool_use","id":"t1","name":"Edit"}]}}'
  echo '{"type":"result","session_id":"s1","result":"done","structured_output":{"done":"x","fragile":"y","next":"z"},"total_cost_usd":0.01}'
  """

  @gate """
  #!/bin/sh
  echo "${GATEHOUSE_ACTOR}|${GATEHOUSE_PREPUSH_BY-unset}|$*" >> "$(dirname "$0")/gate.log"
  echo '{"name":"format","status":"passed","findings":[]}'
  """

  defp executable!(path, body) do
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
    path
  end

  @tag scenario: "coding-loop/FR-2018/S1"
  @tag env: %{"GATEHOUSE_PREPUSH_BY" => "loop-train"}
  test "a coder turn runs as an agent with no grant, whatever the runner holds", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    log = Path.join(dir, "turn.log")

    cli =
      executable!(Path.join(dir, "fake-claude"), """
      cat > /dev/null
      echo "coder actor=$GATEHOUSE_ACTOR by=${GATEHOUSE_PREPUSH_BY-unset}" >> "#{log}"
      echo coder > lib/coder.ex
      git add -A && git commit -q -m "coder commit"
      #{@stream}
      """)

    {{:ok, :converged, _loop}, _} =
      run_loop(root, ["c"], [], agent: Cli, agent_opts: [executable: cli])

    assert "coder actor=agent by=unset" in String.split(File.read!(log), "\n", trim: true)
  end

  @tag scenario: "coding-loop/FR-2018/S2"
  test "the runner's prepush holds the train's grant, its finish grade the verdict's", %{dir: dir} do
    gate = Path.join(dir, "gate.sh")
    File.write!(gate, @gate)
    File.chmod!(gate, 0o755)
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    Gate.check(root, "prepush", "main", command: [gate])
    Gate.check(root, "prepush", "main", command: [gate], prepush_by: "loop-verdict")
    Gate.check(root, "precommit", "main", command: [gate])

    assert String.split(File.read!(Path.join(dir, "gate.log")), "\n", trim: true) == [
             "agent|loop-train|prepush --base main --json",
             "agent|loop-verdict|prepush --base main --json",
             "agent|unset|precommit --base main --json"
           ]
  end

  @tag scenario: "coding-loop/FR-2018/S2"
  test "the finish grade asks its prepush as the verdict", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    test = self()

    check = fn wt, gate, _base, opts ->
      if gate == "prepush", do: send(test, {:prepush_by, opts[:prepush_by]})
      check(wt)
    end

    run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
      review: [verdict("pass")],
      check: check
    )

    assert_received {:prepush_by, "loop-verdict"}
  end
end
