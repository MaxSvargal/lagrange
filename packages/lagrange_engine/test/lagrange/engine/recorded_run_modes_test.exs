defmodule Lagrange.Engine.RecordedRunModesTest do
  @moduledoc "`engine/FR-622`: recording is kept per call, replay is served from it, both inside their limits."
  # Sync: process_global_state -- fail_next_put/1 writes application configuration
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Engine
  alias Lagrange.Engine.Executor.Recording
  alias Lagrange.Engine.Invocations
  alias Lagrange.Engine.Test.RecordedRuns

  @moduletag given: [:tenant, scope: :platform_admin]

  defp calls do
    receive do
      {:executed, :counting, _role} -> 1 + calls()
    after
      0 -> 0
    end
  end

  defp artifact_keys(scope, run) do
    run.id
    |> Engine.list_run_artifacts!(scope: scope)
    |> Enum.reject(&(&1.type == :executor_recording))
    |> Enum.map(&{&1.type, &1.key})
    |> Enum.sort()
  end

  defp invocations(scope, run),
    do: run.id |> Engine.executor_calls!(scope: scope) |> Map.new(&{&1.request_key, &1})

  @tag subject: "engine/FR-622/S1"
  test "a recorded run keeps one recording per call, with reply and effects" do
    house = RecordedRuns.house_scope()
    run = RecordedRuns.run(house, :record)
    keys = RecordedRuns.request_keys(run, house)

    assert [_ | _] = keys

    for key <- keys do
      assert {:ok, recording} = Recording.fetch(house, key)
      assert recording.tenant_id == house.tenant.id
      assert [_ | _] = recording.reply_lines
      assert %{workspace_patch: patch, artifact_keys: list} = recording.effects
      assert is_binary(patch)
      assert is_list(list)
    end

    assert length(Recording.for_run(house.tenant.id, run.id)) == length(keys)
  end

  @tag subject: "engine/FR-622/S2"
  test "a recording that cannot be stored costs only the recording" do
    house = RecordedRuns.house_scope()
    expected = RecordedRuns.run(house, :live)

    Recording.fail_next_put(:enospc)
    recorded = RecordedRuns.run(house, :record)

    assert recorded.state == expected.state
    assert recorded.terminal_cause == expected.terminal_cause
    assert [_unrecorded] = Engine.unrecorded_calls!(recorded.id, scope: house)
  end

  @tag subject: "engine/FR-622/S3"
  test "a run admitted with no mode is live and records nothing" do
    house = RecordedRuns.house_scope()
    {:ok, admitted} = RecordedRuns.admit(house, nil)
    assert admitted.executor_mode == :live

    run = RecordedRuns.run(house, nil)
    assert run.executor_mode == :live

    for key <- RecordedRuns.request_keys(run, house) do
      assert Recording.fetch(house, key) == {:error, :not_found}
    end
  end

  @tag subject: "engine/FR-622/S4"
  test "a run outside the house tenant is refused in record, a house run is not", %{
    scope: scope
  } do
    assert {:error, error} = RecordedRuns.admit(scope, :record)
    assert Exception.message(error) =~ "house tenant"

    assert {:ok, run} = RecordedRuns.admit(RecordedRuns.house_scope(), :record)
    assert run.executor_mode == :record
  end

  @tag subject: "engine/FR-622/S5"
  test "a replayed run reaches the recorded state without calling the executor" do
    house = RecordedRuns.house_scope()
    recorded = RecordedRuns.run(house, :record)
    assert calls() == 1

    replayed = RecordedRuns.run(house, :replay)

    assert calls() == 0
    assert replayed.state == recorded.state
    assert artifact_keys(house, replayed) == artifact_keys(house, recorded)
  end

  @tag subject: "engine/FR-622/S6"
  test "a miss ends the run naming the key and the differing component" do
    house = RecordedRuns.house_scope()
    _recorded = RecordedRuns.run(house, :record)
    assert calls() == 1

    replayed = RecordedRuns.run(house, :replay, "render the recorded", :render_object)

    assert calls() == 0
    assert replayed.terminal_cause == :recording_missing

    assert %{"key" => missing, "differs_in" => ["input_key"]} =
             RecordedRuns.terminal_detail(replayed, house)

    assert is_binary(missing)
  end

  @tag subject: "engine/FR-622/S7"
  test "a live origin cannot be admitted in replay" do
    assert {:error, error} =
             RecordedRuns.admit(RecordedRuns.house_scope(), :replay, "render the recorded", :live)

    assert Exception.message(error) =~ "origin"
  end

  @tag subject: "engine/FR-622/S8"
  test "a served call leaves a replayed invocation that is not counted as spend" do
    house = RecordedRuns.house_scope()
    recorded = RecordedRuns.run(house, :record)
    spend_before = Invocations.tenant_spend(house, :today)

    replayed = RecordedRuns.run(house, :replay)

    recorded_calls = invocations(house, recorded)
    replayed_calls = invocations(house, replayed)
    assert Enum.sort(Map.keys(replayed_calls)) == Enum.sort(Map.keys(recorded_calls))

    for {key, call} <- replayed_calls do
      original = Map.fetch!(recorded_calls, key)
      assert call.origin == :replayed
      assert call.reported? == original.reported?
      assert call.input_tokens == original.input_tokens
      assert {:ok, recording} = Recording.fetch(house, key)
      assert call.recording_id == recording.id
    end

    assert Decimal.equal?(Invocations.tenant_spend(house, :today), spend_before)
  end
end
