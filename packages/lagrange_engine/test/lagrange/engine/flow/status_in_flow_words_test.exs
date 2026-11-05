defmodule Lagrange.Engine.Flow.StatusWordsTest do
  @moduledoc "`engine/FR-563`: a flow's run reads in flow words."
  # protects: engine/FR-563/S1 - Flow.status/2 answers the current step,
  # the finished steps and the open asks by step, naming no stage or role.
  # protects: engine/FR-563/S2 - every event a flow run publishes names its
  # step under `step`, beside `stage` and `role` until their removal.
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

  @tag scenario: "engine/FR-563/S2"
  test "a subscriber reads the step on every event of a flow run", %{scope: scope} do
    report = Test.start(AskFlows.Write, %{"topic" => "cats"}, scope: scope)
    {:ok, _topic} = Lagrange.Engine.Events.subscribe(report.run)

    report = Test.settle(report.run, scope)
    assert_receive {:run_event, %{kind: :gate_opened, payload: opened}}
    assert words(opened) == {"write", "write", "write"}

    Test.answer(report, :approve)
    assert_receive {:run_event, %{kind: :terminal, payload: terminal}}
    assert words(terminal) == {"post", "post", "post"}

    stored =
      Lagrange.Engine.RunEvent
      |> Ash.Query.for_read(:for_run, %{run_id: report.run.id})
      |> Ash.read!(authorize?: false)

    assert stored != []
    assert Enum.all?(stored, fn event -> elem(words(event.payload), 0) != nil end)
  end

  defp words(payload) do
    get = fn key -> payload[key] || payload[Atom.to_string(key)] end
    {get.(:step), get.(:stage), get.(:role)}
  end
end
