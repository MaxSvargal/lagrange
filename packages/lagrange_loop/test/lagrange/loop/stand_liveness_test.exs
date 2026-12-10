defmodule Lagrange.Loop.StandLivenessTest do
  # protects: coding-loop/FR-2189 no run of the stand stalls without a named reason and owner
  use Lagrange.Loop.Case, async: true

  @moduletag timeout: 300_000

  alias Lagrange.Loop.Stand.{Catalog, Failure, World}

  @one %{"c" => planned("status: approved\n", %{spec: nil})}

  @tag scenario: "coding-loop/FR-2189/S1"
  test "a run left waiting with no owner fails the scenario", %{dir: dir} do
    w = stand_world(dir, @one, stall_ticks: 3, block: ["c"]) |> World.step()
    [run] = World.task_runs(w.root)
    Ash.update!(run, %{}, action: :hold)

    w = World.steps(w, 3)

    error = assert_raise Failure, fn -> World.step(w) end
    assert error.message =~ "run #{String.slice(run.id, 0, 8)} of c task 1.1 is waiting"
    assert error.message =~ "stall after tick 5"
    assert error.message =~ "no progress since tick 2"
  end

  @tag scenario: "coding-loop/FR-2189/S2"
  test "a silent session ends and frees its slot", %{dir: dir} do
    partial = %{"partial" => true, "done" => "half", "fragile" => "nothing", "next" => "the rest"}

    w =
      stand_world(dir, @one,
        script: %{"c" => [%{note: partial}, %{silent: 30}]},
        once: true,
        stall_ticks: 3
      )
      |> World.steps(4)

    waiting = for run <- World.task_runs(w.root), run.state == :waiting, do: run
    assert waiting != []
    for run <- waiting, do: assert({_reason, _owner} = World.parked(run))

    units = Path.wildcard(Path.join([w.bin, "units", "lagrange-loop-*"]))
    assert units != []
    assert Enum.all?(units, &(File.read!(&1) == "inactive\n"))
    assert w.blocked == %{}
  end

  for scenario <- Catalog.all() do
    @tag scenario: "coding-loop/FR-2189/S3"
    @tag stand: scenario.name
    if scenario.open do
      test "#{scenario.name} stays red until #{scenario.open} lands", %{dir: dir} do
        scenario = Catalog.fetch(unquote(scenario.name))
        result = Catalog.run(scenario, dir, sup: sup())

        assert result.result == :fail,
               "#{scenario.name} now passes: drop its open: #{scenario.open} in the catalog"
      end
    else
      test "#{scenario.name} ends in its declared state", %{dir: dir} do
        scenario = Catalog.fetch(unquote(scenario.name))
        result = Catalog.run(scenario, dir, sup: sup())
        assert {result.name, result.failure} == {scenario.name, nil}
      end
    end
  end

  defp sup,
    do: start_supervised!(Supervisor.child_spec(Task.Supervisor, id: make_ref()))
end
