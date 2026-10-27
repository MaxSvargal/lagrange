defmodule Lagrange.Engine.Evals.ExperimentsTest do
  @moduledoc "A project's arm is stable, and the split follows the weights (`agents/FR-283`)."
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.Engine.Evals.Experiment
  alias Lagrange.Engine.Evals.ExperimentArm
  alias Lagrange.Engine.Evals.Experiments

  @arms [
    %ExperimentArm{id: "control", key: "control", control?: true, weight: 1},
    %ExperimentArm{id: "lean", key: "lean", control?: false, weight: 3}
  ]

  defp experiment(percent), do: %Experiment{key: "planner-off", allocation_percent: percent}

  @tag subject: "Lagrange.Engine.Evals.Experiments.pick/3#stable"
  property "a project gets the same arm on every call" do
    check all(project_id <- StreamData.repeatedly(&Ash.UUID.generate/0)) do
      first = Experiments.pick(experiment(60), @arms, project_id)
      assert Experiments.pick(experiment(60), @arms, project_id) == first
    end
  end

  @tag subject: "Lagrange.Engine.Evals.Experiments.pick/3#split"
  test "over 10 000 projects the split is within 2 points of the allocation and the weights" do
    picks = for _ <- 1..10_000, do: Experiments.pick(experiment(60), @arms, Ash.UUID.generate())
    counts = Enum.frequencies_by(picks, &(&1 && &1.key))

    assert_in_delta (counts["control"] + counts["lean"]) / 10_000, 0.60, 0.02
    assert_in_delta counts["lean"] / (counts["control"] + counts["lean"]), 0.75, 0.02
  end

  @tag subject: "Lagrange.Engine.Evals.Experiments.pick/3#bounds"
  test "no project is assigned at 0 percent, and every project at 100" do
    ids = for _ <- 1..500, do: Ash.UUID.generate()

    assert Enum.all?(ids, &is_nil(Experiments.pick(experiment(0), @arms, &1)))
    assert Enum.all?(ids, &Experiments.pick(experiment(100), @arms, &1))
  end
end
