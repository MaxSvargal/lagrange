defmodule Lagrange.Engine.Flow.SignalRefusedTest do
  @moduledoc "`engine/FR-594`: a platform signal a run refuses is told."
  # Sync: node_global -- drains the shared stages queue and sets the Logger level of a module.
  use Lagrange.Engine.Test.DataCase, async: false

  import Ecto.Query, only: [from: 2]
  import ExUnit.CaptureLog

  alias Lagrange.Engine.Cancellation
  alias Lagrange.Engine.Flow.Signals
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.Flows
  alias Lagrange.Platform.TestRepo, as: Repo

  require Ash.Query

  @moduletag given: [:tenant, scope: :platform_admin]
  @event [:lagrange, :engine, :signal, :refused]

  setup do
    test = self()
    handler = "signal-refused-#{inspect(test)}"

    :telemetry.attach(
      handler,
      @event,
      fn _event, measure, meta, _ -> send(test, {:refused, measure, meta}) end,
      nil
    )

    Logger.put_module_level(Signals, :debug)

    on_exit(fn ->
      :telemetry.detach(handler)
      Logger.delete_module_level(Signals)
    end)
  end

  defp child_id(run_id) do
    Stage
    |> Ash.Query.filter(run_id == ^run_id and role == :build)
    |> Ash.read_one!(authorize?: false)
    |> Map.fetch!(:input)
    |> Map.fetch!("child_run_id")
  end

  # In SQL: no action completes a parent while its detached child runs.
  defp complete!(run_id) do
    Repo.update_all(
      from(r in "engine_runs", where: r.id == type(^run_id, :binary_id)),
      set: [state: "completed"]
    )
  end

  @tag scenario: "engine/FR-594/S1"
  test "a child ending under a parent already over is a debug line and no telemetry",
       %{scope: scope} do
    parent = Test.run(Flows.Joining, %{}, scope: scope)
    child = child_id(parent.run.id)
    Test.settle(child, scope)
    complete!(parent.run.id)

    log =
      capture_log([level: :debug], fn ->
        assert {:ok, _} =
                 Cancellation.cancel(Ash.get!(Run, child, authorize?: false), :cancelled_by_user,
                   authorize?: false
                 )
      end)

    assert log =~ parent.run.id
    assert log =~ ":run_finished"
    refute log =~ "[warning]"
    refute_received {:refused, _, _}
  end

  @tag scenario: "engine/FR-594/S2"
  test "an unexpected refusal is a warning and one telemetry event" do
    run_id = Ash.UUID.generate()

    log =
      capture_log(fn ->
        assert :ok = Signals.sent("media job j1", run_id, {:error, :not_found})
      end)

    assert log =~ "media job j1"
    assert log =~ run_id
    assert log =~ "not_found"

    assert_received {:refused, %{count: 1},
                     %{sender: "media job j1", run_id: ^run_id, reason: :not_found}}

    refute_received {:refused, _, _}
  end
end
