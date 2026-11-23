defmodule Lagrange.Loop.LoadRedVerdictTest do
  # protects: testing/FR-1479, a load-red gate verdict that reaches the coder as a red, or counts as the lane's red
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Gate

  @gate """
  #!/bin/sh
  echo '{"name":"affected","status":"environment","kind":"load-red","findings":[]}'
  exit 75
  """

  defp gate!(dir) do
    path = Path.join(dir, "gate.sh")
    File.write!(path, @gate)
    File.chmod!(path, 0o755)
    path
  end

  @tag scenario: "testing/FR-1479/S2"
  test "a load-red step parses to the environment kind and no finding" do
    out = ~s({"name":"affected","status":"environment","kind":"load-red","findings":[]}\n)

    assert %{environment: :load_red, findings: [], passed: false, failing: []} =
             Gate.parse(out, 75)
  end

  @tag scenario: "testing/FR-1479/S2"
  test "the runner starts no fix turn and parks the task for a requeue", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    gate = gate!(dir)

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        check: fn d, g, b, o -> Gate.check(d, g, b, o ++ [command: [gate]]) end
      )

    assert length(ScriptedAgent.requests(script)) == 1
    assert events(loop, "repair") == []
    assert events(loop, "restart") == []

    assert [%{data: %{"verdict" => "waiting", "environment" => "load_red"}}] =
             events(loop, "verdict")

    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "load-red"
    assert run.ask =~ "under its budget"
  end
end
