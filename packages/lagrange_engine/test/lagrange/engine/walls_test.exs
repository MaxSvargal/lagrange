defmodule Lagrange.Engine.WallsTest do
  @moduledoc """
  `Lagrange.Engine.Walls.record/1` (`agents/FR-291`): at most one row per stage
  and code, counting repeats, and never failing its caller.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Walls
  alias Lagrange.Engine.Test.Generators

  @moduletag given: [:tenant, :scope]
  setup %{scope: scope, tenant: tenant} do
    project = Generators.Projects.project(owner_ref: tenant.id, name: "walls")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "walls"}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          starting_stage: :say,
          instruction: "build",
          environment_id: Ash.UUID.generate()
        },
        scope: scope
      )

    stage = Engine.begin_stage!(%{run_id: run.id, role: :say, attempt: 1}, scope: scope)
    {:ok, run: run, stage: stage, scope: scope, admin: Generators.Accounts.platform_admin()}
  end

  @tag subject: "Lagrange.Engine/same-code-one-stage-twice"
  test "the same code on one stage twice is one row counting 2 (agents/FR-291)", ctx do
    wall = %{run_id: ctx.run.id, stage_id: ctx.stage.id, code: :repeated_tool_call}
    assert :ok = Walls.record(Map.put(wall, :detail, %{tool: "Read"}))
    assert :ok = Walls.record(Map.put(wall, :detail, %{tool: "Read"}))

    assert [row] = Engine.list_walls_for_run!(ctx.run.id, actor: ctx.admin)
    assert row.detail["count"] == 2
    assert row.detail["tool"] == "Read"
    assert row.kind == :progress
  end

  @tag subject: "Lagrange.Engine/wall-no-stage-one-row"
  test "a wall with no stage is one row per run and code (agents/FR-291)", ctx do
    assert :ok = Walls.record(%{run_id: ctx.run.id, code: :stopped_by_person})
    assert :ok = Walls.record(%{run_id: ctx.run.id, code: :stopped_by_person})

    assert [row] = Engine.list_walls_for_run!(ctx.run.id, actor: ctx.admin)
    assert row.stage_id == nil
    assert row.detail["count"] == 2
  end

  @tag subject: "Lagrange.Engine/invariant-wall-records-kind-repair"
  test "an invariant wall records its kind and repair time (agents/FR-291)", ctx do
    repaired = DateTime.utc_now()

    assert :ok =
             Walls.record(%{
               run_id: ctx.run.id,
               code: :some_invariant,
               kind: :invariant,
               repaired_at: repaired
             })

    assert [row] = Engine.list_walls_for_run!(ctx.run.id, actor: ctx.admin)
    assert row.kind == :invariant
    assert row.repaired_at
  end

  @tag subject: "Lagrange.Engine/tenant-reads-own-run-s"
  test "a tenant reads its own run's walls and no other's (agents/FR-291)", ctx do
    :ok = Walls.record(%{run_id: ctx.run.id, code: :reply_reasked})
    assert [_] = Engine.list_walls_for_run!(ctx.run.id, scope: ctx.scope)

    other = Generators.Tenancy.active_tenant()
    other_scope = scope_for(other.id)
    assert [] = Engine.list_walls_for_run!(ctx.run.id, scope: other_scope)
  end
end
