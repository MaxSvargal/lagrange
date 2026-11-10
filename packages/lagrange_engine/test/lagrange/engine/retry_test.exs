defmodule Lagrange.Engine.RetryTest do
  @moduledoc "`Lagrange.Engine.retry_run/2`: a stopped run retried from the stage it stopped in."
  use Lagrange.Engine.Test.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators
  alias Lagrange.Engine.Workers.StageWorker

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.project(owner_ref: tenant.id, name: "retry-test")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "retry"}, scope: scope)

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
    {:ok, run: run, thread: thread}
  end

  defp stopped(ctx) do
    shout = stage(ctx, :shout, %{"objective" => "say"})
    shout = Engine.record_plan!(shout, %{"steps" => [%{"title" => "shout it"}]}, scope: ctx.scope)
    shout = Engine.finish_stage!(shout, :ok, %{output: %{"said" => "SAY"}}, scope: ctx.scope)

    say = stage(ctx, :say, %{"objective" => "say again"})
    Engine.finish_stage!(say, :continuations_exhausted, %{}, scope: ctx.scope)

    {:ok, _plan} =
      Engine.record_artifact(
        %{
          run_id: ctx.run.id,
          type: :shouted,
          storage: :inline,
          content: %{"said" => "SAY"},
          digest: "d"
        },
        scope: ctx.scope
      )

    run =
      Engine.fail_run!(ctx.run, :continuations_exhausted, %{failed_stage: :say}, scope: ctx.scope)

    {run, shout}
  end

  defp stage(ctx, role, input) do
    Engine.begin_stage!(%{run_id: ctx.run.id, role: role, attempt: 1, input: input},
      scope: ctx.scope
    )
  end

  @tag scenario: "engine/FR-606/S1"
  test "engine/FR-606/S1: a stopped run continues from its stopped stage with what it finished",
       ctx do
    {run, shout} = stopped(ctx)

    assert {:ok, %{from: from, run: successor}} = Engine.retry_run(run.id, scope: ctx.scope)
    assert from.id == run.id
    assert successor.thread_id == ctx.thread.id
    assert successor.state == :running
    assert successor.current_stage == :say

    assert [copy] = Engine.list_stages_for_run!(successor.id, scope: ctx.scope)
    assert copy.role == :shout and copy.outcome == :ok
    assert copy.reused_from_stage_id == shout.id

    copied = Engine.list_stage_artifacts!(copy.id, scope: ctx.scope)
    assert :stage_plan in Enum.map(copied, & &1.type)
    assert :stage_output in Enum.map(copied, & &1.type)

    run_level =
      Engine.list_run_artifacts!(successor.id, scope: ctx.scope)
      |> Enum.filter(&is_nil(&1.stage_id))

    assert [%{type: :shouted, content: %{"said" => "SAY"}}] = run_level

    assert_enqueued(
      worker: StageWorker,
      args: %{"run_id" => successor.id, "role" => "say", "input" => %{"objective" => "say again"}}
    )

    refute_enqueued(worker: StageWorker, args: %{"run_id" => successor.id, "role" => "shout"})
    assert Engine.get_run!(run.id, scope: ctx.scope).state == :failed
  end

  @tag scenario: "engine/FR-606/S2"
  test "engine/FR-606/S2: a second press, or a run that has not stopped, is refused", ctx do
    assert {:error, {:not_retryable, _id, {:not_stopped, :running}}} =
             Engine.retry_run(ctx.run.id, scope: ctx.scope)

    {run, _shout} = stopped(ctx)
    assert {:ok, _retried} = Engine.retry_run(run.id, scope: ctx.scope)

    assert {:error, {:not_retryable, _id, :thread_moved_on}} =
             Engine.retry_run(run.id, scope: ctx.scope)
  end
end
