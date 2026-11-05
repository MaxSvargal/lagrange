defmodule Lagrange.Engine.Flow.IdentityDefaultsRunTest do
  @moduledoc """
  `engine/FR-573/S1`: a flow that declares neither `conversation` nor
  `capacity.holds_tenant_slot?` runs as the same flow declaring both `true`.
  """
  # protects: engine/FR-573/S1 - an undeclared flow's runs are refused
  # without a thread, admitted, hold one tenant slot while running and none
  # after, exactly as the flow declaring the options does.
  use Lagrange.Engine.Test.DataCase, async: true

  import Lagrange.Engine.Test.SharedHelpers, only: [reload: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Admission
  alias Lagrange.Engine.Test.Generators

  # The two flows differ only in the declared options. Nothing here reads
  # `Pipeline.Info`: a reader that bypassed it would still agree with an
  # `Info` comparison, so the oracle is the run, the slot count and the thread.
  @flows [:identity_undeclared, :identity_declared]

  @moduletag given: [:tenant, :scope]
  setup %{tenant: tenant} do
    %{project: Generators.project(owner_ref: tenant.id, name: "identity-defaults")}
  end

  defp admission(ctx) do
    {:ok, row} = Admission.open(ctx.tenant.id, scope: ctx.scope)
    row
  end

  defp admit(ctx, pipeline, thread_id) do
    Engine.admit_run(
      %{
        tenant_id: ctx.tenant.id,
        thread_id: thread_id,
        project_id: ctx.project.id,
        pipeline: pipeline,
        route: pipeline,
        instruction: "note it",
        scope_snapshot: %{"tenant_id" => ctx.tenant.id}
      },
      scope: ctx.scope
    )
  end

  # One run of `pipeline` from admission to its end, with what each step saw.
  defp drive(ctx, pipeline) do
    thread =
      Engine.open_thread!(ctx.tenant.id, ctx.project.id, %{title: "#{pipeline}"},
        scope: ctx.scope
      )

    {:error, unthreaded} = admit(ctx, pipeline, nil)
    {:ok, run} = admit(ctx, pipeline, thread.id)
    claimed = Admission.claim(run, scope: ctx.scope)
    running = Engine.start_run!(run, %{current_stage: :identity_noter}, scope: ctx.scope)
    while_running = {running.holds_tenant_slot?, admission(ctx).active_runs}
    Engine.complete_run!(running, %{}, scope: ctx.scope)
    ended = reload(run)

    %{
      unthreaded: Exception.message(unthreaded) =~ "needs a thread and a project",
      claimed: claimed,
      thread: ended.thread_id == thread.id,
      while_running: while_running,
      after: {ended.state, ended.holds_tenant_slot?, admission(ctx).active_runs}
    }
  end

  @tag subject: "engine/FR-573/S1"
  test "engine/FR-573/S1 an undeclared flow runs as one declaring conversation and a tenant slot",
       ctx do
    [undeclared, declared] = Enum.map(@flows, &drive(ctx, &1))

    assert declared == %{
             unthreaded: true,
             claimed: :ok,
             thread: true,
             while_running: {true, 1},
             after: {:completed, false, 0}
           }

    assert undeclared == declared
  end
end
