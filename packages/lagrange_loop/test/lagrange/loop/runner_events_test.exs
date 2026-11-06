defmodule Lagrange.Loop.RunnerEventsTest do
  # protects: the loop's turns, repairs, verdicts and outcomes reach the shared event envelope under actor loop, and the gates it runs carry its change and task (verification/FR-1127; coding-loop/FR-168)
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Gate

  @gate """
  #!/bin/sh
  echo "$GATEHOUSE_ACTOR|$GATEHOUSE_CHANGE|$GATEHOUSE_TASK|$GATEHOUSE_MODEL" >> "$(dirname "$0")/gate.log"
  red=$(grep -rl RED lib 2>/dev/null | head -1)
  if [ -n "$red" ]; then
    echo '{"name":"format","status":"failed","findings":[{"file":"'"$red"'","line":3,"message":"not formatted"}],"fix":"mix format"}'
    exit 1
  fi
  echo '{"name":"format","status":"passed","findings":[]}'
  """

  defp envelope(root) do
    for %{"source" => "loop"} = event <- Gatehouse.Events.read(root, with_test: true),
        do: event
  end

  test "a task with one repair gives its turns, the repair and its outcome under actor loop",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    {{:ok, :converged, _loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "RED"}}, %{write: %{"lib/a.ex" => "a"}}])

    events = envelope(root)
    kinds = Enum.map(events, & &1["kind"])

    assert Enum.count(kinds, &(&1 == "loop_turn")) == 2
    assert Enum.count(kinds, &(&1 == "loop_repair")) == 1

    for event <- events, event["kind"] in ~w(loop_turn loop_repair) do
      assert {event["change"], event["task"], event["actor"]} == {"c", "1.1", "loop"}
    end

    [turn | _] = for %{"kind" => "loop_turn"} = e <- events, do: e
    assert turn["model"] != nil
    assert is_integer(turn["data"]["output"])
    assert is_integer(turn["data"]["wall_ms"])

    assert [%{"data" => %{"outcome" => "converged", "scope" => "task"}}, %{"data" => loop}] =
             for(%{"kind" => "loop_outcome"} = e <- events, do: e)

    assert loop["scope"] == "loop"
  end

  test "the gate the loop runs carries its change and task", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    gate = Path.join(dir, "gate.sh")
    File.write!(gate, @gate)
    File.chmod!(gate, 0o755)

    check = fn dir, name, base, opts -> Gate.check(dir, name, base, [command: [gate]] ++ opts) end

    {{:ok, :converged, _}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], check: check)

    lines = dir |> Path.join("gate.log") |> File.read!() |> String.split("\n", trim: true)
    assert Enum.any?(lines, &String.starts_with?(&1, "agent|c|1.1|"))
  end
end
