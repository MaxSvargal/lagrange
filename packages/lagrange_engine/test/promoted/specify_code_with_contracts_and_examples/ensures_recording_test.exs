defmodule Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.EnsuresRecordingTest.Recorder do
  @moduledoc "The product's wall recorder, as `Lagrange.Observability.WallRecorder` writes it."
  @behaviour Lagrange.Verification.Recorder

  @impl true
  def record(%{run_id: run_id} = violation) when is_binary(run_id) do
    Lagrange.Engine.Walls.record(%{
      run_id: run_id,
      code: :"#{violation.check}_violated",
      kind: :verification,
      detail: violation.detail || %{}
    })
  end

  def record(_violation), do: :ok
end

defmodule Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.EnsuresRecordingTest do
  @moduledoc """
  `verification/FR-005/S2`: while recording, a flow step's broken invariant
  reaches the recorder with its run, and the run still completes. The flow
  is the fixture flow `Lagrange.Engine.Test.Flows.Drifting`.
  """
  # Sync: app_env -- switches the node's verification mode and recorder
  use Lagrange.Engine.Test.DataCase, async: false

  @moduletag given: [:tenant, :scope]

  alias Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.EnsuresRecordingTest.Recorder

  defp recording(fun) do
    LagrangeTestKit.Config.with_config(:lagrange_resource, %{
      Lagrange.Verification.Runtime => [mode: :record, recorder: Recorder]
    })

    fun.()
  end

  @tag scenario: "verification/FR-005/S2"
  @tag subject: "verification/FR-005/S2/while-recording-a-step-s-broken-invariant"
  test "while recording, a step's broken invariant walls a run that still completes", %{
    scope: scope
  } do
    flow = Lagrange.Engine.Test.Flows.Drifting
    report = recording(fn -> Lagrange.Engine.Test.run(flow, %{}, scope: scope) end)

    assert report.run.state == :completed
    assert Enum.any?(report.stages, &(&1.role == :after))

    walls =
      Lagrange.Engine.RunWall
      |> Ash.read!(authorize?: false)
      |> Enum.filter(&(&1.run_id == report.run.id and &1.kind == :verification))

    assert [wall] = walls
    assert wall.code == :invariant_violated
    assert wall.detail["step"] == "count"
  end
end
