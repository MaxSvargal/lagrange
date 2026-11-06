defmodule Lagrange.Engine.StageRunnerPipelinesTest do
  @moduledoc """
  `agents/FR-397/S1`: each pipeline has its own stage slots in
  `Lagrange.Engine.StageRunner`, and a stage past its pipeline's cap waits.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Engine.StageRunner

  @tag subject: "Lagrange.Engine.StageRunner/each-pipeline-has-its-own-stage-slots"
  test "each pipeline has its own stage slots, and a stage past the cap waits" do
    name = :"fr_397_runner_#{System.unique_integer([:positive])}"
    start_supervised!({StageRunner, pipelines: %{build: 2, capture: 1}, name: name})

    gate = self()

    hold = fn ->
      send(gate, {:started, self()})
      receive(do: (:release -> :ok))
    end

    assert {:ok, c1} = StageRunner.start_stage(name, :capture, hold)
    assert {:wait, _} = StageRunner.start_stage(name, :capture, hold)
    assert {:ok, b1} = StageRunner.start_stage(name, :build, hold)

    assert_receive {:started, ^c1}
    assert_receive {:started, ^b1}

    assert StageRunner.running(name, :capture) == 1
    assert StageRunner.running(name, :build) == 1
  end
end
