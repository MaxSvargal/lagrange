defmodule Lagrange.Engine.Port.RunInternalsTest do
  @moduledoc "`engine/FR-574`: what a product reached the runner, stage worker and admission for, through `Flow` and `Port.AgentRuns`."
  use Lagrange.Engine.Test.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Flow
  alias Lagrange.Engine.Port.AgentRuns
  alias Lagrange.Engine.Port.AgentRuns.Refused
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.AskFlows
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, :scope]

  setup %{tenant: tenant} do
    %{project: Generators.project(owner_ref: tenant.id, name: "run-internals")}
  end

  defp runs(tenant_id) do
    Run
    |> Ash.Query.filter(tenant_id == ^tenant_id)
    |> Ash.read!(authorize?: false)
  end

  defp admitted(ctx) do
    thread =
      Engine.open_thread!(
        ctx.tenant.id,
        ctx.project.id,
        %{title: "internals-#{System.unique_integer([:positive])}"},
        scope: ctx.scope
      )

    Engine.admit_run!(
      %{
        tenant_id: ctx.tenant.id,
        thread_id: thread.id,
        project_id: ctx.project.id,
        starting_stage: :shout,
        instruction: "say it",
        scope_snapshot: %{"tenant_id" => ctx.tenant.id}
      },
      scope: ctx.scope
    )
  end

  @tag subject: "Lagrange.Engine.Flow/refused-start-leaves-no-run"
  test "a refused start answers the facade's refusal and records no run", ctx do
    {_actor, other_scope} = Lagrange.Examples.Given.actor(:other_tenant, ctx.tenant)
    %Run{id: id} = Test.start(AskFlows.Write, %{"topic" => "dogs"}, scope: other_scope).run
    before = length(runs(ctx.tenant.id))

    assert {:error, %Refused{} = refused} =
             Flow.start(AskFlows.Write, %{"topic" => "cats"},
               scope: ctx.scope,
               subject: {Run, id}
             )

    assert Exception.message(refused) =~ "Lagrange.Engine.Run #{id}"
    assert length(runs(ctx.tenant.id)) == before
  end

  @tag subject: "Lagrange.Engine.Flow/worker-runs-its-steps"
  test "a process run's step job is the flow worker's", ctx do
    assert {:ok, run} = Flow.start(AskFlows.Write, %{"topic" => "cats"}, scope: ctx.scope)
    assert [_job] = all_enqueued(worker: Flow.worker(), args: %{"run_id" => run.id})
  end

  @tag subject: "Lagrange.Engine.Port.AgentRuns/enqueue-stage"
  test "a chat run's stage is queued for the stage worker", ctx do
    run = admitted(ctx)

    assert {:ok, job} = AgentRuns.enqueue_stage(run, :shout, %{})
    assert job.worker == inspect(AgentRuns.stage_worker())
    assert [_job] = all_enqueued(worker: AgentRuns.stage_worker(), args: %{"run_id" => run.id})
  end

  @tag subject: "Lagrange.Engine.Port.AgentRuns/tenant-slots"
  test "a slot is claimed under the cap and occupied past it", ctx do
    {:ok, row} = AgentRuns.slots(ctx.tenant.id, scope: ctx.scope)
    Engine.set_concurrent_run_cap!(row, %{concurrent_run_cap: 1}, authorize?: false)
    first = admitted(ctx)
    second = admitted(ctx)

    assert :ok = AgentRuns.claim_slot(first, scope: ctx.scope)
    assert {:error, :at_capacity} = AgentRuns.claim_slot(second, scope: ctx.scope)
    assert :ok = AgentRuns.occupy_slot(second, scope: ctx.scope)
    assert {:ok, %{active_runs: 2}} = AgentRuns.slots(ctx.tenant.id, scope: ctx.scope)
  end
end
