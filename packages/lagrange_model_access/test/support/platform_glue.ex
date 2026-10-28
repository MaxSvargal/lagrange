defmodule Lagrange.ModelAccess.TestSupport.PlatformGlue do
  @moduledoc "The package's side of `Lagrange.Engine.Test.Glue`: the platform's test database, tenants and projects (`engine/FR-445`)."
  @behaviour Lagrange.Engine.Test.Glue

  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  @impl true
  def sandbox(tags) do
    Lagrange.Platform.DataCase.setup_sandbox(tags)
    LagrangeTestKit.IdleDb.track(tags)
  end

  @impl true
  def tenant, do: Tenancy.tenant_with_scope()

  @impl true
  def project(tenant_id) do
    Lagrange.Platform.Standalone.Project
    |> Ash.Changeset.for_create(:create, %{owner_ref: tenant_id, name: "kit"}, authorize?: false)
    |> Ash.create!()
  end
end
