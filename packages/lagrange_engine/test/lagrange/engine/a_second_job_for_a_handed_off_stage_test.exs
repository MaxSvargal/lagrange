defmodule Lagrange.Engine.ASecondJobForAHandedOffStageTest do
  @moduledoc """
  `engine/FR-427`: a start job for a stage already finished and handed off,
  such as one an old node enqueues under the old worker name during a rolling restart,
  ends before it takes the run's lease, runs nothing and writes nothing.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  import Ecto.Query, only: [from: 2]

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.StageLease
  alias Lagrange.Engine.Workers.StageWorker
  alias Lagrange.Platform.TestRepo, as: Repo
  alias Lagrange.Engine.Test.Generators

  @tag subject: "Lagrange.Engine.StageLease/second-job-finished-stage-calls"
  test "a second job for a finished stage calls no executor" do
    run = running_run()

    stage =
      Engine.begin_stage!(%{run_id: run.id, role: :shout, attempt: 1, input: %{}},
        authorize?: false
      )

    Engine.finish_stage!(stage, :ok, %{output: %{"plan" => "done"}}, authorize?: false)

    {:ok, _event} =
      Engine.emit_run_event(
        %{
          run_id: run.id,
          kind: :handoff,
          stage_id: stage.id,
          payload: %{from: :shout, to: :say, attempt: 1, input: %{}}
        },
        authorize?: false
      )

    :ok = StageLease.take(run.id, "node-b/1")
    events = events(run)

    assert :ok =
             StageWorker.perform(%Oban.Job{
               args: %{"run_id" => run.id, "role" => "shout", "attempt" => 1, "input" => %{}},
               attempt: 1,
               max_attempts: 3
             })

    assert Ash.get!(Run, run.id, authorize?: false).stage_lease_holder == "node-b/1"
    assert events(run) == events
  end

  defp events(run) do
    Repo.all(
      from(e in "engine_run_events",
        where: e.run_id == type(^run.id, :binary_id),
        select: e.id
      )
    )
  end

  defp running_run do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    uid = System.unique_integer([:positive])
    project = Generators.Projects.project(owner_ref: tenant.id, name: "handed-off-#{uid}")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "t-#{uid}"}, scope: scope)

    %{
      tenant_id: tenant.id,
      thread_id: thread.id,
      project_id: project.id,
      starting_stage: :shout,
      instruction: "a settings screen",
      scope_snapshot: %{"tenant_id" => tenant.id}
    }
    |> Engine.admit_run!(scope: scope)
    |> Engine.start_run!(%{current_stage: :shout}, scope: scope)
  end
end
