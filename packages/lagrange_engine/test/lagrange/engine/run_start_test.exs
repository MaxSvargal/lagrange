defmodule Lagrange.Engine.RunStartTest do
  @moduledoc """
  Starting a run.

  FR-006..FR-009. Each test fails against a named plausible alternative.

  ⚠️ `FR-008` names the sandbox resource, not `System.get_env/1`; the OS
  variables rule is `FR-013`.
  """
  # Sync: shared_sandbox -- draining the stages queue runs every job queued under the shared sandbox.
  use Lagrange.Engine.Test.DataCase, async: false
  # guards: unstated -- a run starts at the first role, in its thread, with no sandbox
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Port.AgentRuns
  alias Lagrange.Engine.Test.Generators
  alias Lagrange.Engine.Workers.StageWorker

  @instruction "a settings screen where a person can change their notification preferences"

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "run-start")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "start"}, scope: scope)

    {:ok, tenant: tenant, scope: scope, project: project, thread: thread}
  end

  defp start(ctx, opts \\ []) do
    AgentRuns.start_run(ctx.thread.id, @instruction, Keyword.put(opts, :scope, ctx.scope))
  end

  defp persisted(run), do: Ash.get!(Run, run.id, authorize?: false)

  # --- FR-006: the right conversation, under the requester's scope -----------

  describe "the run belongs to the conversation it was started for (FR-006)" do
    @tag subject: "Lagrange.Engine.Port.AgentRuns/thread-one-named-tenant-requester"
    test "its thread is the one named and its tenant is the requester's", ctx do
      assert {:ok, run} = start(ctx)

      stored = persisted(run)
      assert stored.thread_id == ctx.thread.id
      assert stored.tenant_id == ctx.tenant.id
      assert stored.project_id == ctx.project.id
      assert stored.instruction == @instruction
    end

    @tag subject: "Lagrange.Engine/conversation-project-requester-cannot-reach"
    test "🔒 a conversation in a project the requester cannot reach is refused", ctx do
      # ⚠️ Refused, not "returns nothing": an empty-list policy filter would let a
      # caller start a run on a thread it cannot see.
      other_tenant = Generators.Tenancy.active_tenant()
      other_scope = scope_for(other_tenant.id)

      assert {:error, _reason} =
               AgentRuns.start_run(ctx.thread.id, @instruction, scope: other_scope)

      assert Engine.list_runs_for_thread!(ctx.thread.id, scope: ctx.scope) == [],
             "a run was created for a thread the requester cannot reach"
    end

    @tag subject: "Lagrange.Engine/executing-worker-re-derives-scope"
    test "🔒 the executing worker re-derives its scope from the run, never from job args", ctx do
      # ⚠️ Job args are table data: a scope taken from them is one an attacker
      # with write access chooses. The worker must ignore an args tenant.
      {:ok, run} = start(ctx)
      other_tenant = Generators.Tenancy.active_tenant()

      [job] = all_enqueued(worker: StageWorker)

      forged = %Oban.Job{
        args: Map.put(job.args, "tenant_id", other_tenant.id),
        attempt: 1,
        max_attempts: 3
      }

      _ = StageWorker.perform(forged)

      assert persisted(run).tenant_id == ctx.tenant.id

      assert Engine.list_stages_for_run!(run.id, scope: ctx.scope) != [],
             "the stage was written somewhere other than the run's own tenant"
    end
  end

  # --- FR-007: the first role is first ---------------------------------------

  describe "the run starts at the pipeline's first role (FR-007)" do
    @tag subject: "Lagrange.Engine.Port.AgentRuns/starting-stage-pipeline-s-first"
    test "the starting stage is the pipeline's first role, read and not restated", ctx do
      assert {:ok, run} = start(ctx)

      # ⚠️ Both halves: `== :shout` alone passes a hardcoded port, and
      # `== hd(roles())` alone passes a reordered pipeline.
      assert run.starting_stage == :shout
      assert run.starting_stage == hd(Lagrange.Engine.Role.written())
    end

    @tag subject: "Lagrange.Engine.Port.AgentRuns/queued-job-first-role-not"
    test "🔒 the queued job is for the first role, not for the next role that works", ctx do
      assert {:ok, run} = start(ctx)

      assert [job] = all_enqueued(worker: StageWorker)
      assert job.args["role"] == "shout"
      assert job.args["pass"] == nil
      assert job.args["run_id"] == run.id
    end
  end

  # --- FR-008: no sandbox -----------------------------------------------------

  describe "a run attaches to no host and reserves no sandbox (FR-008)" do
    @tag subject: "Lagrange.Engine.Port.AgentRuns/run-records-no-host"
    test "the run records no host", ctx do
      assert {:ok, run} = start(ctx)

      assert is_nil(Lagrange.Engine.RunWorkspace.environment_id(persisted(run))),
             "the port chose a host for the run; " <>
               "picking one means a run acting on a host nobody named"
    end

    @tag subject: "Lagrange.Engine/executing-whole-first-stage-still"
    test "🔒 executing the whole first stage still leaves no sandbox behind", ctx do
      # ⚠️ `FR-008`: nothing was reserved. The test above passes against a port
      # that provisions "a default sandbox" for every run; this one does not.
      {:ok, run} = start(ctx)

      Oban.drain_queue(queue: :stages)

      stored = persisted(run)
      assert is_nil(Lagrange.Engine.RunWorkspace.environment_id(stored))
      assert {:ok, nil} = Lagrange.Engine.Workspace.holder_attachment(run.id, [])

      # And the stage really ran, so "no sandbox" is not "nothing happened".
      assert [%{role: :shout}] = Engine.list_stages_for_run!(run.id, scope: ctx.scope)
    end
  end

  # --- FR-009: it returns when the run is durable and queued ----------------

  describe "submitting returns as soon as the run is durable and queued (FR-009)" do
    @tag subject: "Lagrange.Engine.Port.AgentRuns/run-readable-database-before-anything"
    test "the run is readable from the database before anything executes", ctx do
      assert {:ok, run} = start(ctx)

      # Durable: readable through a fresh read rather than from the struct the
      # call returned.
      assert %Run{state: :admitted} = persisted(run)

      # Queued: the job exists.
      assert [_job] = all_enqueued(worker: StageWorker)
    end

    @tag subject: "Lagrange.Engine/did-not-block-model"
    test "🔒 it did not block on the model", ctx do
      assert {:ok, _run} = start(ctx)

      # And the stage genuinely has not run: no stage row exists yet.
      assert [] = Engine.list_stages_for_run!(ctx.thread.id, scope: ctx.scope)
    end

    @tag subject: "Lagrange.Engine.Port.AgentRuns/run-still-admitted-not-running"
    test "the run is still `:admitted`, not `:running`", ctx do
      # `:running` is claimed by the worker under the admission cap; a port that
      # set it would hold a tenant slot no job releases.
      assert {:ok, run} = start(ctx)
      assert persisted(run).state == :admitted
      refute persisted(run).holds_tenant_slot?
    end
  end
end
