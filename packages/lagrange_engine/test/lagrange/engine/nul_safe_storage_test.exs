defmodule Lagrange.Engine.NulSafeStorageTest do
  @moduledoc "A NUL byte costs one U+FFFD, not the row (`engine/FR-550`)."
  use Lagrange.Engine.Test.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 1]
  import Lagrange.Engine.Test.SharedHelpers, only: [stage!: 2, reload: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Manifest
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Test.Generators

  setup do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.project(owner_ref: tenant.id, name: "nul-#{uid()}")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "t-#{uid()}"}, scope: scope)

    run =
      %{
        tenant_id: tenant.id,
        thread_id: thread.id,
        project_id: project.id,
        starting_stage: :shout,
        instruction: "a settings screen",
        scope_snapshot: %{"tenant_id" => tenant.id}
      }
      |> Engine.admit_run!(scope: scope)
      |> Engine.start_run!(%{current_stage: :shout}, scope: scope)

    %{run: run, scope: scope}
  end

  @tag scenario: "engine/FR-550/S1"
  test "a transcript line holding NUL is stored with U+FFFD, and the next seq follows", ctx do
    first =
      Engine.emit_run_event!(
        %{run_id: ctx.run.id, kind: :model_output, payload: %{"text" => "built\0done"}},
        scope: ctx.scope
      )

    second = Engine.emit_run_event!(%{run_id: ctx.run.id, kind: :plan}, scope: ctx.scope)

    assert reload(first).payload == %{"text" => "built\uFFFDdone"}
    assert second.seq == first.seq + 1
  end

  @tag scenario: "engine/FR-550/S2"
  test "a manifest holding NUL is stored, under the digest of what is stored", ctx do
    stage = stage!(ctx, ctx.run)
    entry = %{"call" => "c1", "role" => "shout", "reported_model" => "claude\0x"}

    assert :ok =
             Manifest.record(
               %Context{run: ctx.run, stage: stage, scope: ctx.scope, role_module: nil},
               entry
             )

    stored = reload(stage)
    assert stored.manifest["c1"]["reported_model"] == "claude\uFFFDx"
    assert stored.manifest_digest == Manifest.digest(stored.manifest)
  end

  defp uid, do: System.unique_integer([:positive])
end
