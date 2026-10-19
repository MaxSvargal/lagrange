defmodule Axonn.Engine.Test.PlatformGlue do
  @moduledoc "The package's own side of `Axonn.Engine.Test.Glue`: the platform's test database, tenants and projects (`agents/FR-445`)."
  @behaviour Axonn.Engine.Test.Glue

  alias Axonn.Platform.TestSupport.Generators.Tenancy
  alias Axonn.Platform.TestSupport.Projects

  @impl true
  def sandbox(tags) do
    Axonn.Platform.DataCase.setup_sandbox(tags)
    Axonn.TestKit.IdleDb.track(tags)
  end

  @impl true
  def tenant, do: Tenancy.tenant_with_scope()

  @impl true
  def project(tenant_id), do: Projects.project(owner_ref: tenant_id, name: "kit")
end
