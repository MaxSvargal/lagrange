defmodule Lagrange.Hosting.TestSupport.PlatformGlue do
  @moduledoc "The package's side of `Lagrange.Engine.Test.Glue`: the platform's test database, tenants and projects (`engine/FR-445`), which the derived suites check out (`testing/FR-1636`)."
  @behaviour Lagrange.Engine.Test.Glue

  alias Lagrange.Platform.TestSupport.Generators.Tenancy
  alias Lagrange.Platform.TestSupport.Projects

  @impl true
  def sandbox(tags) do
    Lagrange.Platform.DataCase.setup_sandbox(tags)
    LagrangeTestKit.IdleDb.track(tags)
  end

  @impl true
  def tenant, do: Tenancy.tenant_with_scope()

  @impl true
  def project(tenant_id), do: Projects.project(owner_ref: tenant_id, name: "kit")
end
