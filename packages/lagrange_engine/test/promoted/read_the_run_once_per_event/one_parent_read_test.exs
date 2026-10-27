defmodule Lagrange.Promoted.ReadTheRunOncePerEvent.OneParentReadTest do
  @moduledoc """
  Promoted out of the archived change read-the-run-once-per-event.

  `tenancy/FR-017/S1` -- emitting a run event reads the run once.
  `tenancy/FR-017/S2` -- an event on another tenant's run is still refused.
  `tenancy/FR-017/S3` -- an event on a terminal run is still refused.
  `tenancy/FR-017/S4` -- a caller's context cannot supply the parent.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  import LagrangeTestKit.Queries, only: [trace_queries: 1]

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.RunEvent
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "one-parent-read")
    run = Generators.Engine.run(scope: scope, project_id: project.id, tenant_id: tenant.id)

    other = Generators.Tenancy.active_tenant()
    other_scope = scope_for(other.id)

    %{run: run, other: other, other_scope: other_scope}
  end

  defp emit(run, opts) do
    Engine.emit_run_event(
      %{run_id: run.id, kind: :model_output, payload: %{"text" => "hi"}},
      opts
    )
  end

  defp stored(run) do
    RunEvent
    |> Ash.Query.filter(run_id == ^run.id and kind == :model_output)
    |> Ash.read!(authorize?: false)
  end

  defp run_reads(fun) do
    {result, queries} = trace_queries(fun)
    {result, Enum.count(queries, &(&1.source == "engine_runs"))}
  end

  @tag subject: "tenancy/FR-017/S1"
  test "emitting a run event reads the run once", ctx do
    {result, reads} = run_reads(fn -> emit(ctx.run, scope: ctx.scope) end)

    assert {:ok, %RunEvent{}} = result
    assert reads == 1
  end

  @tag subject: "tenancy/FR-017/S2"
  test "an event on another tenant's run is refused", ctx do
    assert {:error, %Ash.Error.Forbidden{}} = emit(ctx.run, scope: ctx.other_scope)
    assert stored(ctx.run) == []
  end

  @tag subject: "tenancy/FR-017/S3"
  test "an event on a terminal run is refused", ctx do
    {:ok, _cancelled} = Engine.cancel_run(ctx.run, :cancelled_by_user, scope: ctx.scope)

    assert {:error, %Ash.Error.Invalid{errors: errors}} = emit(ctx.run, scope: ctx.scope)
    assert Enum.any?(errors, &(Map.get(&1, :field) == :run_id))
    assert stored(ctx.run) == []
  end

  @tag subject: "tenancy/FR-017/S4"
  test "a caller's context cannot supply the parent", ctx do
    %Run{} = run = ctx.run
    forged = %{run | tenant_id: ctx.other.id, state: :running}
    claim = %{axonn_parent: %{{Run, ctx.run.id} => forged}}

    assert {:error, %Ash.Error.Forbidden{}} =
             emit(ctx.run, scope: ctx.other_scope, context: claim)

    assert stored(ctx.run) == []
  end
end
