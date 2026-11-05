defmodule Lagrange.Engine.Port.SignalRaceTest do
  @moduledoc """
  `engine/FR-572`: a signal is acknowledged only when it was written, and a
  run that ends between the facade's read and the engine's lock refuses it.
  """
  # protects: engine/FR-572 -- the facade's :ok means the signal is in the run's log.
  # Sync: node_global -- binds a global telemetry handler and drains the shared stages queue.
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Engine.Port.AgentRuns
  alias Lagrange.Engine.Port.AgentRuns.Refused
  alias Lagrange.Engine.Test

  @moduletag given: [:tenant, scope: :platform_admin]

  defp received(report), do: for(%{kind: :signal_received} = e <- report.events, do: e.payload)

  # The seam: Ash ends a read of a run with `[:ash, <domain>, :read, :stop]`.
  # The first one in this process after arming is the facade's own read, so
  # the handler ends the run there, before the engine takes the run's lock.
  defp end_after_first_read(waiting) do
    test = self()
    id = {__MODULE__, make_ref()}
    event = [:ash, Ash.Domain.Info.short_name(Lagrange.Engine), :read, :stop]

    :telemetry.attach(
      id,
      event,
      fn _event, _measure, meta, _ ->
        if self() == test and meta[:resource] == Lagrange.Engine.Run and
             Process.delete(:end_the_run) do
          Test.signal(waiting, :answered, %{"answer" => "first"})
        end
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)
    Process.put(:end_the_run, true)
  end

  @tag scenario: "engine/FR-572/S1"
  test "a run that ends between the facade's read and the lock refuses the signal",
       %{scope: scope} do
    waiting = Test.run(Lagrange.Engine.Test.Flows.Signals, %{}, scope: scope)
    assert waiting.run.state == :waiting
    end_after_first_read(waiting)

    assert {:error, %Refused{reason: :run_finished, detail: :completed}} =
             AgentRuns.signal(waiting.run.id, :answered, %{"answer" => "late"}, scope: scope)

    after_end = Test.resume(waiting)
    assert after_end.run.state == :completed
    assert [%{"payload" => %{"answer" => "first"}}] = received(after_end)
  end

  @tag scenario: "engine/FR-572/S2"
  test "a waiting run takes the signal and holds one :signal_received with the payload",
       %{scope: scope} do
    waiting = Test.run(Lagrange.Engine.Test.Flows.Signals, %{}, scope: scope)

    assert :ok = AgentRuns.signal(waiting.run.id, :answered, %{"answer" => "yes"}, scope: scope)

    assert [%{"name" => "answered", "payload" => %{"answer" => "yes"}}] =
             received(Test.resume(waiting))
  end
end
