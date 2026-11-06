defmodule Lagrange.Engine.CompactionPassLogTest do
  @moduledoc "`deployment/FR-092/S2`: a compaction pass logs what it archived."
  # Sync: node_global -- the pass archives every tenant's idle runs, so a run a committing test ends mid-pass skews its count.
  use Lagrange.Engine.Test.DataCase, async: false

  import Ecto.Query, only: [from: 2]
  import ExUnit.CaptureLog
  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Clock
  alias Lagrange.Engine.Test.Generators
  alias Lagrange.Engine.Workers.CompactRunHistoryWorker

  @moduletag given: [:tenant]
  @day 24 * 60 * 60

  defp finished_run(ctx, events) do
    thread =
      Engine.open_thread!(
        ctx.tenant.id,
        ctx.project.id,
        %{title: "pass-#{System.unique_integer([:positive])}"},
        scope: ctx.scope
      )

    run =
      %{
        tenant_id: ctx.tenant.id,
        thread_id: thread.id,
        project_id: ctx.project.id,
        starting_stage: :shout,
        instruction: "compact me",
        scope_snapshot: %{"tenant_id" => ctx.tenant.id}
      }
      |> Engine.admit_run!(scope: ctx.scope)
      |> Engine.start_run!(%{current_stage: :shout}, scope: ctx.scope)

    for n <- 1..events//1 do
      {:ok, _event} =
        Engine.emit_run_event(
          %{run_id: run.id, kind: :model_output, payload: %{text: "#{n}"}, fan_out?: false},
          authorize?: false
        )
    end

    Engine.cancel_run!(run, :cancelled_by_user, %{}, scope: ctx.scope)
  end

  defp event_count(run) do
    {:ok, events} = Engine.list_events_for_run(run.id, authorize?: false)
    length(events)
  end

  setup %{tenant: tenant} do
    project = Generators.project(owner_ref: tenant.id, name: "compaction-log")
    %{project: project, scope: scope_for(tenant.id)}
  end

  @tag scenario: "deployment/FR-092/S2"
  test "a compaction pass logs what it archived", ctx do
    idle = [finished_run(ctx, 2), finished_run(ctx, 3)]
    finished_run(ctx, 1)
    expected = idle |> Enum.map(&event_count/1) |> Enum.sum()
    idle_ids = Enum.map(idle, & &1.id)

    now = DateTime.add(DateTime.utc_now(), 31 * @day, :second)
    Clock.Fake.bind(now)

    # The pass reads every tenant's runs. Committing tests that ran before this
    # module may have left some, which now count as not idle.
    Lagrange.Platform.TestRepo.update_all(
      from(r in "engine_runs", where: r.id not in type(^idle_ids, {:array, Ecto.UUID})),
      set: [terminated_at: now]
    )

    Logger.put_module_level(CompactRunHistoryWorker, :info)
    on_exit(fn -> Logger.delete_module_level(CompactRunHistoryWorker) end)

    log =
      capture_log([level: :info], fn ->
        assert :ok = CompactRunHistoryWorker.perform(%Oban.Job{args: %{"enabled?" => true}})
      end)

    assert log =~ "run history compaction pass: 2 runs archived, #{expected} events"
  end
end
