defmodule Lagrange.Assets.ReferencedProvenanceTest do
  @moduledoc """
  The third provenance, `:referenced`.

  `assets/FR-003` is that the creating action sets the provenance and no caller
  can. So the grade is both directions: a row made through `:reserve` never
  reads back `:referenced`, and a row made through `:reserve_referenced` always
  does. The second half alone would pass against an action that accepted
  `origin`; the first half alone would pass against one that never wrote it.

  And the new action is a second door into the table, so it is held to the
  first door's policy: another tenant's project is refused exactly as
  `:reserve` refuses it.

  Fault injection: delete `set_attribute(:origin, :referenced)` from
  `:reserve_referenced`. The row then carries no origin, `allow_nil?: false`
  refuses it, and "always reads back :referenced" fails.
  """
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Assets
  alias Lagrange.Platform.TestSupport.Generators

  @woff "wOFF" <> :binary.copy(<<0>>, 40)

  setup do
    tenant = Generators.Tenancy.active_tenant()
    other = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    other_scope = scope_for(other.id)

    project =
      Lagrange.Platform.TestSupport.Projects.project(owner_ref: tenant.id, name: "provenance")

    %{tenant: tenant, other: other, scope: scope, other_scope: other_scope, project: project}
  end

  @tag subject: "Lagrange.Assets/reserve-never-writes-referenced-reserve"
  test ":reserve never writes :referenced, and :reserve_referenced always does", ctx do
    owner = %{tenant_id: ctx.tenant.id, project_id: ctx.project.id}

    uploaded = Assets.reserve_asset!("notes.txt", "text/plain", owner, scope: ctx.scope)
    kept = Assets.reserve_referenced_asset!("face.woff", "font/woff", owner, scope: ctx.scope)

    assert Assets.get_asset!(uploaded.id, scope: ctx.scope).origin == :uploaded
    assert Assets.get_asset!(kept.id, scope: ctx.scope).origin == :referenced
    assert :referenced in Lagrange.Assets.Asset.origins()
  end

  @tag subject: "Lagrange.Assets/neither-create-action-accepts-origin"
  test "neither create action accepts an origin from its caller", ctx do
    owner = %{tenant_id: ctx.tenant.id, project_id: ctx.project.id, origin: :generated}

    assert {:error, %Ash.Error.Invalid{}} =
             Assets.reserve_referenced_asset("face.woff", "font/woff", owner, scope: ctx.scope)
  end

  @tag subject: "Lagrange.Assets/another-tenant-project-refused-reserve"
  test "another tenant's project is refused by :reserve_referenced as by :reserve", ctx do
    # The attacker's own tenant_id, pointing at the victim's project -- the shape
    # `Lagrange.Scope.Checks.OwnsParent` exists to refuse.
    hostile = %{tenant_id: ctx.other.id, project_id: ctx.project.id}

    assert {:error, %Ash.Error.Forbidden{}} =
             Assets.reserve_asset("notes.txt", "text/plain", hostile, scope: ctx.other_scope)

    assert {:error, %Ash.Error.Forbidden{}} =
             Assets.reserve_referenced_asset("face.woff", "font/woff", hostile,
               scope: ctx.other_scope
             )
  end

  @tag subject: "Lagrange.Assets/store-referenced-4-keeps-bytes"
  test "store_referenced/4 keeps the bytes and the media type it was given", ctx do
    {:ok, store} = Agent.start_link(fn -> %{} end)

    transport = fn
      %{method: :put, key: key, body: body} ->
        Agent.update(store, &Map.put(&1, key, body))
        {:ok, %{status: 200, headers: %{}, body: ""}}

      %{method: :get, key: key} ->
        {:ok, %{status: 200, headers: %{}, body: Agent.get(store, & &1[key])}}
    end

    assert {:ok, asset} =
             Assets.store_referenced(ctx.project.id, "face.woff", {"font/woff", @woff},
               scope: ctx.scope,
               transport: transport
             )

    assert asset.origin == :referenced
    assert asset.state == :stored
    assert asset.media_type == "font/woff"
    assert {:ok, %{body: @woff}} = Assets.read_asset(asset, transport: transport)
  end
end
