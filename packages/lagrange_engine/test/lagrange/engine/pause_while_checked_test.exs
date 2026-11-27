defmodule Lagrange.Engine.PauseWhileCheckedTest do
  @moduledoc "`engine/FR-623`: a run is paused while its finished step's after-checks run."
  use Lagrange.Engine.Test.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Engine
  alias Lagrange.Engine.Pause
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.StageSettlement
  alias Lagrange.Engine.Test.EchoRoles.Heard
  alias Lagrange.Engine.Test.Generators
  alias Lagrange.Engine.Test.Report

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.project(owner_ref: tenant.id, name: "pause-while-checked")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "pause"}, scope: scope)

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

    run = Engine.start_run!(run, %{current_stage: :shout}, scope: scope)

    stage =
      Engine.begin_stage!(
        %{run_id: run.id, role: :shout, attempt: 1, input: %{"objective" => "say"}},
        scope: scope
      )

    on_exit(fn -> Heard.release(run.id) end)
    {:ok, run: run, stage: stage}
  end

  @tag subject: "engine/FR-623/S1"
  test "engine/FR-623/S1: a pause during the after-checks parks the run on that step", ctx do
    {settling, checker} = settle_held(ctx)

    assert {:ok, gate} = Pause.request(ctx.run, scope: ctx.scope)
    assert gate.kind == :paused
    assert gate.stage_id == ctx.stage.id

    assert Task.await(settling) == :ok
    refute Process.alive?(checker)
    assert {:ok, %{id: open}} = Engine.open_gate_for_run(ctx.run.id, scope: ctx.scope)
    assert open == gate.id
    assert events_of(ctx, :handoff) == []
    assert events_of(ctx, :check_judged) == []
  end

  @tag subject: "engine/FR-623/S2"
  test "engine/FR-623/S2: resuming runs the step's checks again and moves on", ctx do
    {settling, _checker} = settle_held(ctx)
    {:ok, _gate} = Pause.request(ctx.run, scope: ctx.scope)
    :ok = Task.await(settling)
    Heard.release(ctx.run.id)

    %{run: run} =
      ctx.run.id
      |> Report.read(ctx.scope)
      |> Lagrange.Engine.Test.answer(:resume, drive: false)

    assert run.state == :running

    assert [%{args: %{"role" => "shout", "attempt" => 1}}] =
             Enum.filter(all_enqueued(), &(&1.args["run_id"] == run.id and &1.queue == "stages"))

    stage = Engine.get_stage!(ctx.stage.id, scope: ctx.scope)
    {:ok, context} = Context.new(run, stage, Lagrange.Engine.Test.EchoRoles.Shout)

    assert :ok =
             StageSettlement.settle_result(
               context,
               %{status: :finished, outcome: :ok, detail: %{}},
               nil
             )

    assert [_judged] = events_of(ctx, :check_judged)
    assert {:ok, %{kind: :echo_ack}} = Engine.open_gate_for_run(ctx.run.id, scope: ctx.scope)
  end

  @tag subject: "engine/FR-623/S3"
  test "engine/FR-623/S3: a step that handed off is not paused", ctx do
    {:ok, stage} = Engine.finish_stage(ctx.stage, :ok, %{output: %{}}, scope: ctx.scope)

    {:ok, _event} =
      Engine.emit_run_event(
        %{run_id: ctx.run.id, kind: :handoff, stage_id: stage.id, payload: %{}},
        scope: ctx.scope
      )

    assert {:error, {:run_not_pausable, _id, :no_open_stage}} =
             Pause.request(ctx.run, scope: ctx.scope)
  end

  defp settle_held(ctx) do
    Heard.hold(ctx.run.id, self())
    {:ok, context} = Context.new(ctx.run, ctx.stage, Lagrange.Engine.Test.EchoRoles.Shout)

    settling =
      Task.async(fn -> StageSettlement.finish(context, :ok, %{"summary" => "say"}, nil) end)

    assert_receive {Heard, :judging, checker}, 5_000
    {settling, checker}
  end

  defp events_of(ctx, kind) do
    ctx.run.id
    |> Engine.list_events_for_run!(scope: ctx.scope)
    |> Enum.filter(&(&1.kind == kind))
  end
end
