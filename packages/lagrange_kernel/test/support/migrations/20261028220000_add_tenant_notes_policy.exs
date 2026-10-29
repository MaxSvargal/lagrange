defmodule Lagrange.Platform.TestSupport.Migrations.AddTenantNotesPolicy do
  @moduledoc "The derived policy on `tenant_notes`, whose resource only the tests declare (`platform/FR-078`)."
  use Ecto.Migration

  def up do
    {create, _drop} =
      Lagrange.Resource.RowLevelSecurity.statements("tenant_notes", :tenant_id, :uuid)

    execute(create)
  end

  def down do
    {_create, drop} =
      Lagrange.Resource.RowLevelSecurity.statements("tenant_notes", :tenant_id, :uuid)

    execute(drop)
  end
end
