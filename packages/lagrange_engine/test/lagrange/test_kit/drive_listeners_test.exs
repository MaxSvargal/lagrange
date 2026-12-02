defmodule Lagrange.Engine.Test.DriveListenersTest do
  @moduledoc "`engine/FR-595`: a driven run's listeners run in the test that drove it."
  # protects: engine/FR-595/S1 - a drive to completion runs the run's
  # run_completed listener once and leaves no job naming the run.
  # protects: engine/FR-595/S2 - another run's :effects job stays queued.
  use Lagrange.Engine.Test.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.AskFlows

  @moduletag given: [:tenant, :scope]

  defp record(scope), do: Test.start(AskFlows.Write, %{"topic" => "dogs"}, scope: scope).run

  defp completed(scope, record_id) do
    if !Lagrange.Engine.Clock.Fake.bound?(), do: Lagrange.Engine.Clock.Fake.bind()

    {:ok, run} =
      Runner.start(AskFlows.Write, %{"topic" => "cats"}, scope: scope, subject: {Run, record_id})

    run |> Test.settle(scope) |> Test.answer(:approve)
  end

  defp naming(run_id),
    do: Enum.filter(all_enqueued([]), &(&1.args["payload"]["run_id"] == run_id))

  @tag scenario: "engine/FR-595/S1"
  test "a listener on run completion runs in the drive", %{scope: scope, tenant: tenant} do
    %Run{id: record_id} = record(scope)
    report = completed(scope, record_id)

    assert report.run.state == :completed
    assert report.listeners == ["moved"]
    assert_received {:moved, ^record_id, "ok", tenant_id}
    assert tenant_id == tenant.id
    refute_received {:moved, _subject, _outcome, _tenant}
    assert naming(report.run.id) == []
  end

  @tag scenario: "engine/FR-595/S2"
  test "another run's effects stay queued", %{scope: scope} do
    other = Ecto.UUID.generate()

    %{"payload" => %{"run_id" => other}}
    |> Oban.Job.new(worker: "AshOban.Signals.Worker", queue: :effects)
    |> Oban.insert!()

    %Run{id: record_id} = record(scope)
    report = completed(scope, record_id)

    assert report.run.state == :completed
    assert [job] = naming(other)
    assert job.queue == "effects"
  end
end
