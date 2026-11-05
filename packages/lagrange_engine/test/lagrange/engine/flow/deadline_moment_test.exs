defmodule Lagrange.Engine.Flow.DeadlineMomentTest do
  @moduledoc "`engine/FR-558`: a deadline can be a moment a function answers."
  # protects: engine/FR-558/S1 - a wait whose deadline function answers the
  # month's close continues at `on_deadline` once the clock passes it.
  # protects: engine/FR-558/S2 - a deadline function answering no moment
  # fails the wait with a reason naming the function.
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Clock
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.DeadlineFlows

  require Ash.Query

  @moduletag given: [:tenant, scope: :platform_admin]

  defp wait_stage(run_id) do
    Stage
    |> Ash.Query.filter(run_id == ^run_id and role == :paid)
    |> Ash.read_one!(authorize?: false)
  end

  @tag scenario: "engine/FR-558/S1"
  test "a deadline on a calendar day", %{scope: scope} do
    Clock.Fake.bind(~U[2026-11-20 10:00:00Z])
    report = Test.run(DeadlineFlows.MonthClose, %{}, scope: scope)

    assert report.run.state == :waiting
    assert wait_stage(report.run.id).deadline_at == ~U[2026-11-25 14:00:00.000000Z]

    report = Test.tick(report, :timer.hours(24 * 4))
    assert report.run.state == :waiting

    report = Test.tick(report, :timer.hours(24 * 1 + 4) + 1_000)

    assert report.run.state == :completed
    assert {:ok, status} = Lagrange.Engine.Flow.status(report.run.id, scope: scope)
    assert :remind in status.finished
    refute :close in status.finished
  end

  @tag scenario: "engine/FR-558/S2"
  test "a wrong answer fails the step by name", %{scope: scope} do
    report = Test.run(DeadlineFlows.NoMoment, %{}, scope: scope)

    assert report.run.state == :failed
    assert report.run.failed_stage == :settlement

    terminal =
      Lagrange.Engine.RunEvent
      |> Ash.Query.filter(run_id == ^report.run.id and kind == :terminal)
      |> Ash.read_one!(authorize?: false)

    reason = terminal.payload["detail"]["reason"]
    assert reason =~ "deadline_not_a_moment"
    assert reason =~ "Lagrange.Engine.Test.DeadlineFlows.Moments, :nothing"
  end
end
