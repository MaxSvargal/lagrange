defmodule Lagrange.Engine.Evals.Replays.ReplayPipelineTest do
  @moduledoc """
  `agents/FR-393`: a replay's run is admitted on the pipeline its item names,
  as `ReplayWorker` starts it through `Port.Live.start_run/3`.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine
  alias Lagrange.Engine.Evals.Replays.Rerun
  alias Lagrange.Engine.Port.Live
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "replay-pipeline")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "replay"}, scope: scope)
    {:ok, scope: scope, thread_id: thread.id}
  end

  @tag subject: "Lagrange.Engine.Port.Live/replayed-echo-run-records-echo"
  test "a replayed echo run records echo", ctx do
    {:ok, view} =
      Live.start_run(ctx.thread_id, "say it twice",
        scope: ctx.scope,
        route: :echo,
        pipeline: :echo,
        route_decided_by: :person,
        route_reason: :person,
        origin: :replay
      )

    run = Ash.get!(Run, view.id, authorize?: false)
    assert run.pipeline == :echo
    assert run.origin == :replay
  end

  @tag subject: "Lagrange.Engine.Evals.Replays.Rerun/rerun-fixture-naming-echo-no"
  test "a rerun fixture naming echo and no route records echo", ctx do
    tenant_id = Lagrange.Scope.tenant_id(ctx.scope)
    spec = Rerun.load(%{"instruction" => "say it", "pipeline" => "echo", "role" => "shout"})

    {:ok, run} = Rerun.admit(tenant_id, "rerun-echo", spec, %{origin: :replay})

    assert run.pipeline == :echo
    assert run.starting_stage == :shout
    assert Rerun.spec(run).pipeline == :echo
  end
end
