defmodule Lagrange.Engine.Flow.TransitionSignalsTest do
  @moduledoc "`engine/FR-559`: a run's end is a signal a product listens to."
  # protects: engine/FR-559/S1 - a durable listener on run_completed hears
  # the subject and the outcome after the commit, once, as the run's tenant.
  # protects: engine/FR-559/S2 - a listener on run_expired hears the subject
  # inside the transaction that moves the run to expired.
  use Lagrange.Engine.Test.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  import Lagrange.Engine.Test.SharedHelpers, only: [backdate!: 1]

  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.AskFlows

  @moduletag given: [:tenant, :scope]

  @worker AshOban.Signals.Worker

  # A record of the caller's tenant to stand as the subject: a run of its own.
  defp record(scope), do: Test.start(AskFlows.Write, %{"topic" => "dogs"}, scope: scope).run

  # A run of `AskFlows.Write` for the record, parked on its `:write` ask.
  defp asking(scope, record_id) do
    if !Lagrange.Engine.Clock.Fake.bound?(), do: Lagrange.Engine.Clock.Fake.bind()

    {:ok, run} =
      Runner.start(AskFlows.Write, %{"topic" => "cats"}, scope: scope, subject: {Run, record_id})

    Test.settle(run, scope)
  end

  defp jobs_for(run_id) do
    Enum.filter(all_enqueued(worker: @worker), &(&1.args["payload"]["run_id"] == run_id))
  end

  @tag scenario: "engine/FR-559/S1"
  test "a finished run moves its subject", %{scope: scope, tenant: tenant} do
    Test.listeners(false)
    %Run{id: record_id} = record(scope)
    report = scope |> asking(record_id) |> Test.answer(:approve)

    assert report.run.state == :completed
    refute_received {:moved, _subject, _outcome, _tenant}

    assert [job] = jobs_for(report.run.id)
    assert job.queue == "effects"
    assert job.args["tenant"] == tenant.id

    assert :ok = perform_job(@worker, job.args)
    assert_received {:moved, ^record_id, "ok", tenant_id}
    assert tenant_id == tenant.id

    assert :ok = perform_job(@worker, job.args)
    refute_received {:moved, _subject, _outcome, _tenant}
  end

  @tag scenario: "engine/FR-559/S2"
  test "an expired run is not silent", %{scope: scope, tenant: tenant} do
    %Run{id: record_id} = record(scope)
    report = asking(scope, record_id)
    backdate!(report.gate)

    assert %{failure: 0} =
             AshOban.Test.schedule_and_run_triggers({Lagrange.Engine.Gate, :expire})

    assert_received {:expired, ^record_id, :expired, tenant_id}
    assert tenant_id == tenant.id
    assert Ash.get!(Run, report.run.id, authorize?: false).state == :expired
  end

  @tag scenario: "engine/FR-559/S2"
  @tag subject: "Lagrange.Engine.Flow.Runner#refused-expiry-keeps-run-parked"
  test "a listener that refuses the expiry keeps the run parked", %{scope: scope} do
    %Run{id: record_id} = record(scope)
    report = asking(scope, record_id)
    backdate!(report.gate)
    Process.put(:run_expired_fails, true)

    AshOban.Test.schedule_and_run_triggers({Lagrange.Engine.Gate, :expire})

    assert_received {:expired, ^record_id, :expired, _tenant}
    assert Ash.get!(Run, report.run.id, authorize?: false).state == :awaiting_input
  end
end
