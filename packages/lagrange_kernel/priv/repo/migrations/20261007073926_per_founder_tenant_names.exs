defmodule Lagrange.Repo.Migrations.PerFounderTenantNames do
  @moduledoc """
  `tenants_unique_name_index` from `[:name]` to `[:created_by_id, :name]`
  (`tenancy/FR-013`). The down step refuses while two founders share a name,
  since the single-column index cannot be built over them.
  """

  use Ecto.Migration

  def up do
    drop_if_exists unique_index(:tenants, [:name], name: "tenants_unique_name_index")

    create unique_index(:tenants, [:created_by_id, :name], name: "tenants_unique_name_index")
  end

  def down do
    execute("""
    DO $$
    BEGIN
      IF EXISTS (SELECT 1 FROM tenants GROUP BY name HAVING count(*) > 1) THEN
        RAISE EXCEPTION 'cannot restore a platform-wide unique organization name: '
          'organizations of different founders share a name; rename them first';
      END IF;
    END
    $$;
    """)

    drop_if_exists unique_index(:tenants, [:created_by_id, :name],
                     name: "tenants_unique_name_index"
                   )

    create unique_index(:tenants, [:name], name: "tenants_unique_name_index")
  end
end
