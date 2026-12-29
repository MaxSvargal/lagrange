defmodule Lagrange.Loop.LoadRedVerdictTest do
  # protects: testing/FR-1479, a load-red gate verdict that reaches the coder as a red, or counts as the lane's red
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Gate

  @gate """
  #!/bin/sh
  echo '{"name":"affected","status":"environment","kind":"load-red","findings":[]}'
  exit 75
  """

  @once """
  #!/bin/sh
  d="$(dirname "$0")"
  echo run >> "$d/runs"
  if [ "$(wc -l < "$d/runs")" -eq 2 ]; then
    echo '{"name":"affected","status":"environment","kind":"load-red","findings":[]}'
    exit 75
  fi
  echo '{"name":"affected","status":"passed","findings":[]}'
  exit 0
  """

  defp calm, do: [load: fn -> 10 end, budget: 40, sleep: fn _ms -> :ok end]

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
  test "the prepush runs again once the load is under the budget", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    gate = Path.join(dir, "once.sh")
    File.write!(gate, @once)
    File.chmod!(gate, 0o755)

    {:ok, readings} = Agent.start_link(fn -> [50, 44, 30] end)

    load = fn ->
      Agent.get_and_update(readings, fn
        [last] -> {last, [last]}
        [first | rest] -> {first, rest}
      end)
    end

    me = self()

    {{:ok, status, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        check: fn d, g, b, o -> Gate.check(d, g, b, o ++ [command: [gate]]) end,
        waits: [load: load, budget: 40, sleep: fn ms -> send(me, {:slept, ms}) end]
      )

    assert status != :waiting
    assert length(ScriptedAgent.requests(script)) == 1
    assert_received {:slept, _}
    assert_received {:slept, _}
    refute_received {:slept, _}

    assert [%{data: %{"source" => "load", "reason" => reason}}] = events(loop, "turn_waiting")
    assert reason =~ "load 50 over the budget of 40"
  end

  @tag scenario: "testing/FR-1479/S2"
  test "a load that stays over the budget parks the task with no rerun", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    gate = Path.join(dir, "once.sh")
    File.write!(gate, @once)
    File.chmod!(gate, 0o755)
    File.write!(Path.join(dir, "runs"), "run\n")

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        check: fn d, g, b, o -> Gate.check(d, g, b, o ++ [command: [gate]]) end,
        waits: [load: fn -> 50 end, budget: 40, limit: 10_000, sleep: fn _ms -> :ok end]
      )

    assert length(ScriptedAgent.requests(script)) == 1

    assert dir |> Path.join("runs") |> File.read!() |> String.split("\n", trim: true) |> length() ==
             2

    [run] = runs(loop)
    assert run.ask =~ "stayed over its budget for 10 s"
  end

  @tag scenario: "testing/FR-1479/S2"
  test "the runner starts no fix turn and parks the task after a second load-red", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    gate = gate!(dir)

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        check: fn d, g, b, o -> Gate.check(d, g, b, o ++ [command: [gate]]) end,
        waits: calm()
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
