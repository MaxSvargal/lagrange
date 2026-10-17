defmodule Axonn.Assets.RunAssetMaterializationTest do
  @moduledoc """
  A started run finds its project's assets as files,
  and a run whose project holds nothing behaves exactly as it did before the
  seam existed.

  ## ⚠️ What "reaches its role" means here, and why it is not a completed run

  `Axonn.Engine.Workers.StageWorker.perform/1`'s preflight is a `with` chain, so
  every step in it can stop the run. The question this file asks is whether
  materialising can, and the observable answer is the **stage row**: it is
  created by `ensure_stage/4`, which sits immediately after the asset step. A
  run that has one got past the preflight; a run cancelled by the preflight has
  none.

  Grading a completed run instead would need the whole model harness stubbed,
  and would then be graded by the stub rather than by the step under test.

  ## ⚠️ The failing case is a real failure, not an injected one

  It removes the object and leaves the `:stored` row -- a store outage, or the
  residue `assets/FR-006` forbids, seen from the run's side. That path reaches
  `Axonn.Storage.Objects.get/2` for real and comes back refused.
  """
  use Axonn.Platform.DataCase, async: true
  use Oban.Testing, repo: Axonn.Platform.TestRepo
  import Axonn.Platform.TestSupport.Helpers, only: [reload: 1]

  alias Axonn.Engine
  alias Axonn.Assets
  alias Axonn.Assets.Materialization
  alias Axonn.Storage.Objects
  alias Axonn.TestSupport.Generators
  alias Axonn.Engine.Workers.StageWorker

  @instruction "add a health endpoint to the gateway"
  @png <<0x89, "PNG\r\n", 0x1A, "\n", 0, 0, 0, 13, "IHDR">>

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {:ok, scope} = Axonn.Scope.for_tenant(tenant.id)
    project = Generators.Hosting.project(owner_ref: tenant.id, name: "run-assets")

    %{tenant: tenant, scope: scope, project: project}
  end

  test "a started run finds its project's assets as files under its own directory", ctx do
    {:ok, asset} = Assets.store_upload(ctx.project.id, "logo.png", @png, scope: ctx.scope)
    on_exit(fn -> Objects.delete(asset.key) end)

    run = started(ctx)
    perform(run, :planner)

    {:ok, directory} = Materialization.directory(%{tenant_ref: run.tenant_id, run_ref: run.id})

    assert File.exists?(Path.join(directory, asset.id <> ".png")),
           """
           The run's own directory does not hold the project's asset.
           `assets/FR-005` gives an agent its files by the filesystem and by no
           other route -- it has no credential and no URL to fall back on, so a
           file that is not here is a file the run cannot see at all.
           """

    assert stage(ctx, run), "the run did not reach its role"
  end

  test "a run whose asset cannot be fetched still reaches its role", ctx do
    {:ok, asset} = Assets.store_upload(ctx.project.id, "logo.png", @png, scope: ctx.scope)

    # The row says `:stored` and the bytes are gone: what a store outage looks
    # like from here, reached through the real client rather than injected.
    :ok = Objects.delete(asset.key)

    run = started(ctx)
    perform(run, :planner)

    assert stage(ctx, run),
           """
           A run was stopped because its assets could not be written. Nothing
           reads that directory yet, so an object-store outage would terminate
           every run in the platform over files no role is asking for -- the
           asymmetry with the workspace check above it is the requirement.
           """

    # ⚠️ Whatever else stopped this run, it was not the assets. The run does
    # terminate here -- there is no model harness in this test -- and the
    # assertion is about the CAUSE, so it cannot go green by the run happening
    # to survive for an unrelated reason.
    refute reload(run).terminal_cause in [:workspace_not_materialized, :assets_not_materialized]
  end

  @tag criterion: "assets/FR-005/S3"
  test "a project holding nothing starts a run exactly as it did before", ctx do
    assert Assets.list_assets_for_project!(ctx.project.id, scope: ctx.scope) == []

    run = started(ctx)
    perform(run, :planner)

    assert stage(ctx, run)

    {:ok, directory} = Materialization.directory(%{tenant_ref: run.tenant_id, run_ref: run.id})
    assert File.ls!(directory) == [], "a run with no assets was given files anyway"
  end

  defp started(ctx) do
    thread =
      Engine.open_thread!(
        ctx.tenant.id,
        ctx.project.id,
        %{title: "run-assets-#{System.unique_integer([:positive])}"},
        scope: ctx.scope
      )

    run =
      Engine.admit_run!(
        %{
          tenant_id: ctx.tenant.id,
          thread_id: thread.id,
          project_id: ctx.project.id,
          starting_stage: :planner,
          instruction: @instruction,
          scope_snapshot: %{"tenant_id" => ctx.tenant.id}
        },
        scope: ctx.scope
      )

    Engine.start_run!(run, %{current_stage: :planner}, scope: ctx.scope)
  end

  defp perform(run, role) do
    StageWorker.perform(%Oban.Job{
      args: %{"run_id" => run.id, "role" => to_string(role), "attempt" => 1, "input" => %{}},
      attempt: 1,
      max_attempts: 3
    })
  end

  defp stage(ctx, run) do
    run.id
    |> Engine.list_stages_for_run!(scope: ctx.scope)
    |> Enum.find(&(&1.role == :planner))
  end
end
