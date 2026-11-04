defmodule Lagrange.Engine.Port.AgentRunsTest do
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine
  alias Lagrange.Engine.Port.AgentRuns
  alias Lagrange.Engine.Port.AgentRuns.Refused
  alias Lagrange.Engine.Port.RunView
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.project(owner_ref: tenant.id, name: "facade")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "facade"}, scope: scope)
    {:ok, thread: thread}
  end

  @tag scenario: "engine/FR-547/S1"
  test "starting a run on a thread with a message gives a view of that run", ctx do
    assert {:ok, %RunView{} = run} =
             AgentRuns.start_run(ctx.thread.id, "build it", scope: ctx.scope)

    assert [%{id: id}] = Engine.list_runs_for_thread!(ctx.thread.id, scope: ctx.scope)
    assert run.id == id
  end

  @tag scenario: "engine/FR-547/S2"
  test "a refused start gives the refusal with its reason, and no run exists", ctx do
    assert {:error, %Refused{reason: :unregistered_pipeline} = refused} =
             AgentRuns.start_run(ctx.thread.id, "build it", scope: ctx.scope, pipeline: :absent)

    assert refused.detail == {:unregistered_pipeline, :absent}
    assert AgentRuns.latest_run(ctx.thread.id, scope: ctx.scope) == {:ok, nil}
  end

  @tag scenario: "engine/FR-547/S3"
  test "signalling a finished run gives the same refusal, saying the run is over", ctx do
    {:ok, run} = AgentRuns.start_run(ctx.thread.id, "build it", scope: ctx.scope)
    {:ok, %{state: state}} = AgentRuns.cancel_run(run.id, scope: ctx.scope)
    assert state in RunView.terminal_states()

    assert {:error, %Refused{reason: :run_finished, detail: ^state}} =
             AgentRuns.signal(run.id, :go, %{}, scope: ctx.scope)
  end
end
