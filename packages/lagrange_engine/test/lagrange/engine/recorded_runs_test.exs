defmodule Lagrange.Engine.RecordedRunsTest do
  @moduledoc "`engine/FR-614`: a recorded run keeps, replays and never crosses tenants."
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Executor.Recording
  alias Lagrange.Engine.Test.RecordedRuns

  @moduletag given: [:tenant, scope: :platform_admin]

  defp calls do
    receive do
      {:executed, :counting, _role} -> 1 + calls()
    after
      0 -> 0
    end
  end

  defp recorded do
    house = RecordedRuns.house_scope()
    run = RecordedRuns.run(house, :record)
    {house, run}
  end

  @tag scenario: "engine/FR-614/S1"
  @tag subject: "engine/FR-614/S1/recorded-run-keeps-its-calls"
  test "a run recorded in the house tenant keeps each call under its key" do
    {house, run} = recorded()

    assert run.state == :completed
    assert [key] = RecordedRuns.request_keys(run, house)
    assert {:ok, recording} = Recording.fetch(house, key)
    assert recording.run_id == run.id
    assert recording.key == key
    assert [_ | _] = recording.reply_lines
    assert %{workspace_patch: _, artifact_keys: _} = recording.effects
    assert calls() == 1
  end

  @tag scenario: "engine/FR-614/S2"
  @tag subject: "engine/FR-614/S2/replay-never-calls-executor"
  test "a replay with the same inputs ends as the recorded run did without the executor" do
    {house, run} = recorded()
    assert calls() == 1

    replayed = RecordedRuns.run(house, :replay)

    assert replayed.state == run.state
    assert replayed.terminal_cause == run.terminal_cause
    assert RecordedRuns.request_keys(replayed, house) == RecordedRuns.request_keys(run, house)
    assert calls() == 0
  end

  @tag scenario: "engine/FR-614/S3"
  @tag subject: "engine/FR-614/S3/recording-not-served-across-tenants"
  test "a recording kept under another tenant's key is never served to it", %{scope: scope} do
    {house, run} = recorded()
    [recording] = Recording.for_run(house.tenant.id, run.id)

    missed = RecordedRuns.run(scope, :replay)
    assert missed.terminal_cause == :recording_missing
    assert %{"key" => key} = RecordedRuns.terminal_detail(missed, scope)

    {:ok, _copy} =
      Recording.import(run, %{
        "header" => Map.put(recording.header, "key", key),
        "lines" => recording.reply_lines,
        "effects" => recording.effects
      })

    replayed = RecordedRuns.run(scope, :replay)

    assert replayed.terminal_cause == :recording_missing
    assert Recording.reads_by_tenant(house.tenant.id, during: replayed.id) == 0
    assert calls() == 1
  end
end
