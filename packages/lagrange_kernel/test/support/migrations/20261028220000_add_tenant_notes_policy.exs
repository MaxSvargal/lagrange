defmodule Lagrange.Platform.TestSupport.Migrations.AddTenantNotesPolicy do
  @moduledoc """
  The derived policy and its base on `tenant_notes`, whose resource only the
  tests declare (`platform/FR-078`, `platform/FR-248`).
  """
  use Ecto.Migration

  alias Lagrange.Resource.RowLevelSecurity

  def up do
    {create, _drop} = RowLevelSecurity.statements("tenant_notes", :tenant_id, :uuid)
    {create_base, _drop_base} = RowLevelSecurity.base_statements("tenant_notes")

    execute(create)
    execute(create_base)
  end

  def down do
    {_create, drop} = RowLevelSecurity.statements("tenant_notes", :tenant_id, :uuid)
    {_create_base, drop_base} = RowLevelSecurity.base_statements("tenant_notes")

    execute(drop_base)
    execute(drop)
  end
end
