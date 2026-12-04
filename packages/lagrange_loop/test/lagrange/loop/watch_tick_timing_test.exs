# protects: coding-loop/FR-418 a watch tick's summary line names its wall time and each phase's
defmodule Lagrange.Loop.WatchTickTimingTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.TaskRun
  alias Lagrange.Loop.Watch

  @phases ~w(base view withdraw start)

  @tag scenario: "coding-loop/FR-418/S1"
  test "coding-loop/FR-418/S1 the summary line names the tick and each phase in whole ms",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build it {tokens: 1000}"])}})
    loop = parked_loop!(root, "c")

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "loop/c/x"},
        action: :start
      )

    Ash.update!(run, %{ask: "blocked: task 1.1: needs a person"}, action: :park)

    {:ok, clock} = Agent.start_link(fn -> 0 end)
    read = fn -> Agent.get_and_update(clock, &{&1, &1 + 5}) end

    [line | _] = root |> tick(tick_clock: read) |> Watch.summary() |> String.split("\n")

    times =
      for [_, phase, ms] <- Regex.scan(~r/\b(tick|base|view|withdraw|start)=(\d+)ms\b/, line),
          into: %{},
          do: {phase, String.to_integer(ms)}

    assert Enum.sort(Map.keys(times)) == Enum.sort(["tick" | @phases])
    assert Enum.all?(@phases, &(times[&1] > 0))
    assert Enum.sum(Enum.map(@phases, &times[&1])) <= times["tick"]
  end
end
