defmodule Lagrange.Hosting.TestSupport.Migrations.AddPageSnapshots do
  @moduledoc "The page snapshots a sleeping site is served from, for the package's suite (`sandbox/FR-330`)."

  use Ecto.Migration

  def up do
    create table(:page_snapshots, primary_key: false) do
      add(:id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true)
      add(:tenant_id, :uuid, null: false)
      add(:path, :text, null: false)
      add(:content_type, :text, null: false)
      add(:body, :binary, null: false)
      add(:captured_at, :utc_datetime_usec, null: false)

      add(
        :environment_id,
        references(:hosting_environments,
          column: :id,
          name: "page_snapshots_environment_id_fkey",
          type: :uuid,
          prefix: "public",
          on_delete: :delete_all
        ),
        null: false
      )
    end

    create unique_index(:page_snapshots, [:environment_id, :path],
             name: "page_snapshots_one_page_per_path_index"
           )

    create index(:page_snapshots, [:tenant_id, :id], name: "page_snapshots_tenant_id_id_index")

    execute("""
    CREATE POLICY lagrange_tenant ON "page_snapshots" USING ("tenant_id" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid) WITH CHECK ("tenant_id" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid)
    """)
  end

  def down do
    execute(~s(DROP POLICY IF EXISTS lagrange_tenant ON "page_snapshots"))
    drop(table(:page_snapshots))
  end
end
