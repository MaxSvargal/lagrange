defmodule Lagrange.Engine.Flow.StatusWordsTest do
  @moduledoc "`engine/FR-563`: a flow's run reads in flow words."
  # protects: engine/FR-563/S1 - Flow.status/2 answers the current step,
  # the finished steps and the open asks by step, naming no stage or role.
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.AskFlows

  @moduletag given: [:tenant, scope: :platform_admin]

  @tag scenario: "engine/FR-563/S1"
  test "a person sees the step, not the stage", %{scope: scope} do
    report = Test.run(AskFlows.Write, %{"topic" => "cats"}, scope: scope)

    assert {:ok, status} = Lagrange.Engine.Flow.status(report.run.id, scope: scope)

    assert status.step == :write
    assert [%{step: :write}] = status.asks
    assert status.outcome == nil
    refute Map.has_key?(status, :stage)
    refute Map.has_key?(status, :role)
    refute Map.has_key?(status, :current_stage)
  end
end
