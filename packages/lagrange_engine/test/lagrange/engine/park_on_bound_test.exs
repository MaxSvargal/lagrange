defmodule Lagrange.Engine.ParkOnBoundTest do
  @moduledoc "`engine/FR-561`: a flow may park on a spent verification bound."
  # protects: engine/FR-561/S1 - a flow declaring `on_bound: :park` waits on a
  # gate carrying the last verdict when its bound is spent, and deciding the
  # gate resumes the step with a fresh bound.
  # protects: engine/FR-561/S2 - a flow without it fails `:verification_exhausted`.
  use Lagrange.Engine.Test.Case, async: true

  alias Lagrange.Engine.Test.BoundFlows

  @moduletag :capture_log

  defp tries(report, role), do: Enum.count(report.stages, &(&1.role == role))

  @tag scenario: "engine/FR-561/S1"
  test "a flow that parks waits on its spent bound with the last verdict", %{scope: scope} do
    {:ok, bound} = Lagrange.Engine.Pipeline.verification_bound()

    report = run(BoundFlows.Park, "never right", scope: scope)

    assert report.run.state == :awaiting_input
    assert report.run.terminal_cause == nil
    assert %{kind: :bound_spent, awaited: awaited} = report.gate
    assert awaited["verdict"]["never"]["verdict"] == "failed"
    assert awaited["bound"] == bound
    assert tries(report, :park_tries) == bound

    resumed = answer(report, :try_again)

    assert resumed.run.state == :awaiting_input
    assert %{kind: :bound_spent} = resumed.gate
    assert resumed.gate.id != report.gate.id
    assert tries(resumed, :park_tries) == 2 * bound
  end

  @tag scenario: "engine/FR-561/S2"
  test "a flow without the declaration fails on its spent bound", %{scope: scope} do
    {:ok, bound} = Lagrange.Engine.Pipeline.verification_bound()

    report = run(BoundFlows.Fail, "never right", scope: scope)

    assert report.run.state == :failed
    assert report.run.terminal_cause == :verification_exhausted
    assert report.gate == nil
    assert tries(report, :fail_tries) == bound
  end
end
