defmodule Lagrange.Engine.ResumeFreshBoundTest do
  @moduledoc "`engine/FR-561/S3`: a person resuming a stopped step gives it a fresh bound."
  use Lagrange.Engine.Test.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Engine
  alias Lagrange.Engine.Gates
  alias Lagrange.Engine.Pause
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.project(owner_ref: tenant.id, name: "resume-fresh-bound")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "resume"}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          instruction: "say the thing",
          scope_snapshot: %{"tenant_id" => tenant.id}
        },
        scope: scope
      )

    {:ok, run: Engine.start_run!(run, %{current_stage: :shout}, scope: scope)}
  end

  defp stopped_at(ctx, attempt, input) do
    stage =
      Engine.begin_stage!(
        %{run_id: ctx.run.id, role: :shout, attempt: attempt, input: input},
        scope: ctx.scope
      )

    {:ok, gate} = Pause.request(ctx.run, scope: ctx.scope)
    {:ok, run} = Gates.decide(gate.id, :resume, %{}, scope: ctx.scope)
    assert run.state == :running
    Engine.get_stage!(stage.id, scope: ctx.scope)
  end

  @tag subject: "engine/FR-561/S3"
  test "engine/FR-561/S3: the rounds spent before the stop are forgiven", ctx do
    stage = stopped_at(ctx, 3, %{"objective" => "say"})

    assert stage.input["forgiven_rounds"] == 2

    assert [%{args: %{"attempt" => 3, "input" => %{"forgiven_rounds" => 2}}}] =
             Enum.filter(
               all_enqueued(),
               &(&1.args["run_id"] == ctx.run.id and &1.queue == "stages")
             )
  end

  @tag subject: "engine/FR-561/S3/first-attempt-forgives-nothing"
  test "engine/FR-561/S3: a stop on the first attempt forgives nothing", ctx do
    assert stopped_at(ctx, 1, %{}).input["forgiven_rounds"] == nil
  end
end
