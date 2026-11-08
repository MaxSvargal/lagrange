defmodule Lagrange.Engine.Flow.RunnerTest do
  @moduledoc """
  `agents/FR-463`, `agents/FR-465`: a refused undo is recorded and the
  unwinding goes on, and a signal is a log entry kept for a live run only.
  """
  # Sync: node_global -- drains the shared stages queue and binds a global telemetry handler.
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Engine.Test

  @moduletag given: [:tenant, scope: :platform_admin]
  setup do
    test = self()
    id = {__MODULE__, make_ref()}

    :telemetry.attach(
      id,
      [:lagrange, :test, :flow_body],
      fn _event, _measure, meta, _ -> send(test, {:hit, meta.step, meta.data}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)
    :ok
  end

  defp hits do
    receive do
      {:hit, step, data} -> [{step, data} | hits()]
    after
      0 -> []
    end
  end

  defp of_kind(report, kind), do: for(%{kind: ^kind} = e <- report.events, do: e.payload)

  defp field(payload, key), do: Map.get(payload, key, Map.get(payload, String.to_atom(key)))

  @tag subject: "Lagrange.Engine.Flow.Runner/undo-keeps-refusing-records-compensation"
  test "an undo that keeps refusing records :compensation_failed and the older steps still unwind",
       %{scope: scope} do
    report = Test.run(Lagrange.Engine.Test.Flows.StuckSaga, %{}, scope: scope)

    assert hits() == [
             {:a, :run},
             {:b, :run},
             {:c, :run},
             {:b, :compensate},
             {:b, :compensate},
             {:a, :compensate}
           ]

    assert [failed] = of_kind(report, :compensation_failed)
    assert field(failed, "step") == "b"
    assert field(failed, "reason") =~ "cannot undo"

    assert Enum.map(of_kind(report, :step_compensated), &field(&1, "step")) == ["a"]
    assert report.run.state == :failed
    assert report.run.failed_stage == :c
  end

  @tag subject: "Lagrange.Engine/signal-received-entry-carries-signal"
  test "a :signal_received entry carries the signal, and a finished run takes none",
       %{scope: scope} do
    waiting = Test.run(Lagrange.Engine.Test.Flows.Signals, %{}, scope: scope)
    done = Test.signal(waiting, :answered, %{"answer" => "yes"})

    assert [received] = of_kind(done, :signal_received)
    assert field(received, "name") == "answered"
    assert field(received, "payload") == %{"answer" => "yes"}
    assert done.run.state == :completed

    assert {:error,
            %Lagrange.Engine.Port.AgentRuns.Refused{reason: :run_finished, detail: :completed}} =
             Lagrange.Engine.Flow.signal(done.run.id, :answered, %{"answer" => "late"},
               scope: scope
             )

    after_end = Test.resume(done)

    assert length(of_kind(after_end, :signal_received)) == 1
    assert after_end.run.state == :completed
  end

  @tag subject: "Lagrange.Engine.Cancellation/cancelling-flow-s-runs-stops"
  test "cancelling a flow's runs stops its waiting runs and leaves other flows alone",
       %{scope: scope} do
    waiting = Test.run(Lagrange.Engine.Test.Flows.Signals, %{}, scope: scope)
    other = Test.run(Lagrange.Engine.Test.Flows.Waits, %{}, scope: scope)

    assert {:ok, 1} = Lagrange.Engine.Cancellation.cancel_flow_runs(:flow_signal)

    assert Test.resume(waiting).run.state == :cancelled
    assert Test.resume(other).run.state == :waiting
  end

  @tag subject: "Lagrange.Engine.Flow.Runner/state-takes-latest-attempt"
  test "a step reads the later result of a role that finished twice", %{scope: scope} do
    first = Test.run(Lagrange.Engine.Test.Flows.Checkpoint, %{}, scope: scope)
    assert {:flaky, %{"step" => "side"}} in hits()

    again =
      Lagrange.Engine.begin_stage!(
        %{run_id: first.run.id, role: :side, attempt: 2, input: %{}},
        scope: scope
      )

    Lagrange.Engine.finish_stage!(again, :ok, %{output: %{"step" => "later"}}, scope: scope)

    done = Test.tick(first, 600_000)

    assert done.run.state == :completed
    assert {:flaky, %{"step" => "later"}} in hits()
  end
end
