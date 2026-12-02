defmodule Lagrange.Engine.Port.SignalAcknowledgedTest do
  @moduledoc """
  `engine/FR-593`: a signal whose write committed while the run was live is
  acknowledged, even when the run ends before the call returns.
  """
  # protects: engine/FR-593 -- a caller is never told "refused" for a signal the run took.
  # Sync: node_global -- binds a global telemetry handler and drains the shared stages queue.
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Engine.Port.AgentRuns
  alias Lagrange.Engine.Test
  alias Lagrange.Platform.TestRepo, as: Repo

  @moduletag given: [:tenant, scope: :platform_admin]

  defp received(report), do: for(%{kind: :signal_received} = e <- report.events, do: e.payload)

  # The seam of `engine/FR-572` moved past the write: the signal's
  # `:signal_received` create marks the write, and the first read of a run
  # that starts outside a transaction after it, the commit having passed,
  # ends the run before the call returns. An implementation that re-reads
  # the run after the engine call answers `:run_finished` here.
  defp end_after_the_write(waiting) do
    test = self()
    id = {__MODULE__, make_ref()}
    domain = Ash.Domain.Info.short_name(Lagrange.Engine)

    :telemetry.attach_many(
      id,
      [[:ash, domain, :create, :stop], [:ash, domain, :read, :start]],
      fn
        [:ash, _, :create, :stop], _measure, meta, _ ->
          if self() == test and meta[:resource] == Lagrange.Engine.RunEvent,
            do: Process.put(:written, true)

        [:ash, _, :read, :start], _measure, meta, _ ->
          if self() == test and meta[:resource] == Lagrange.Engine.Run and
               Process.get(:written) == true and not Repo.in_transaction?() and
               Process.delete(:end_the_run) do
            Test.signal(waiting, :answered, %{"answer" => "first"})
          end
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)
    Process.put(:end_the_run, true)
  end

  @tag scenario: "engine/FR-593/S1"
  test "a run that ends after the signal's write acknowledges the signal", %{scope: scope} do
    waiting = Test.run(Lagrange.Engine.Test.Flows.Signals, %{}, scope: scope)
    assert waiting.run.state == :waiting
    end_after_the_write(waiting)

    assert :ok = AgentRuns.signal(waiting.run.id, :answered, %{"answer" => "late"}, scope: scope)

    after_end = Test.resume(waiting)
    assert after_end.run.state == :completed
    assert %{"answer" => "late"} in Enum.map(received(after_end), & &1["payload"])
  end
end
