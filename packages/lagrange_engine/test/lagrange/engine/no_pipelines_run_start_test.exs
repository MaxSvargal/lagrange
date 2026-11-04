defmodule Lagrange.Engine.NoPipelinesRunStartTest do
  @moduledoc "A run on a host that registers no pipeline is refused, not crashed (`engine/FR-475`)."
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine
  alias Lagrange.Engine.Port.AgentRuns
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.project(owner_ref: tenant.id, name: "no-pipelines")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "start"}, scope: scope)

    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Lagrange.Engine => Keyword.delete(Lagrange.Engine.Config.all(), :pipelines)
    })

    {:ok, thread: thread}
  end

  @tag subject: "Lagrange.Engine.Run.Request/no-pipeline-registered-refused"
  test "starting a run with no pipeline registered returns an error naming the missing config",
       ctx do
    assert {:error, %AgentRuns.Refused{reason: :no_pipeline_registered}} =
             AgentRuns.start_run(ctx.thread.id, "build it", scope: ctx.scope)

    assert {:error, error} = Engine.request_run(ctx.thread.id, "build it", nil, scope: ctx.scope)
    assert Exception.message(error) =~ "no pipeline is registered"
    assert Engine.list_runs_for_thread!(ctx.thread.id, scope: ctx.scope) == []
  end

  @tag subject: "Lagrange.Engine.Changes.SettlePipeline/no-pipeline-registered-refused"
  test "admitting a run with no pipeline registered is invalid on its pipeline", ctx do
    for action <- [:admit, :admit_house] do
      changeset =
        Ash.Changeset.for_create(Run, action, %{tenant_id: ctx.tenant.id, instruction: "x"},
          authorize?: false
        )

      refute changeset.valid?, "#{action}"

      assert Enum.any?(
               changeset.errors,
               &(&1.field == :pipeline and &1.message =~ "no pipeline is registered")
             )
    end
  end
end
