defmodule Lagrange.Hosting.Beam.PlatformActorTest do
  @moduledoc "The platform actor reaches gateway bookkeeping; a tenant's actor is still refused."
  use Lagrange.Platform.DataCase, async: true

  require Ash.Query

  alias Lagrange.Hosting.Actor
  alias Lagrange.Hosting.Beam.Gateway
  alias Lagrange.Hosting.Beam.Placement
  alias Lagrange.Hosting.Beam.WorkspaceHome

  setup do
    gateway =
      Ash.Seed.seed!(Gateway, %{
        node_name: "gw-#{System.unique_integer([:positive])}@host",
        launch_target: "gw@10.77.0.9",
        max_sandboxes: 10,
        memory_total_mb: 4096,
        hardening_available: true,
        status: :available
      })

    %{gateway: gateway, tenant: Actor.for_tenant_id(Ash.UUID.generate())}
  end

  test "a tenant's actor cannot read a gateway the platform actor reads", ctx do
    query = Ash.Query.filter(Gateway, id == ^ctx.gateway.id)

    assert {:error, %Ash.Error.Forbidden{}} = Ash.read(query, actor: ctx.tenant)
    assert {:ok, [%Gateway{}]} = Ash.read(query, actor: Actor.platform())
  end

  test "a tenant's actor cannot claim a workspace home the platform actor claims", ctx do
    claim = fn workspace, actor ->
      Ash.create(WorkspaceHome, %{workspace: workspace, gateway_id: ctx.gateway.id},
        action: :claim,
        actor: actor
      )
    end

    workspace = "tenant-#{System.unique_integer([:positive])}/project"

    assert {:error, %Ash.Error.Forbidden{}} = claim.(workspace, ctx.tenant)
    assert {:ok, %WorkspaceHome{state: :home}} = claim.(workspace, Actor.platform())
  end

  test "a tenant's actor cannot place a sandbox the platform actor places", ctx do
    place = fn actor ->
      Ash.create(
        Placement,
        %{
          sandbox_id: "sandbox-#{System.unique_integer([:positive])}",
          gateway_id: ctx.gateway.id,
          cookie_ref: "cookie",
          memory_mb: 512
        },
        action: :place,
        actor: actor
      )
    end

    assert {:error, %Ash.Error.Forbidden{}} = place.(ctx.tenant)
    assert {:ok, %Placement{active: true}} = place.(Actor.platform())
  end
end
