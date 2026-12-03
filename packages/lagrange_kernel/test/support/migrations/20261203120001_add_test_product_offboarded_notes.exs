defmodule Lagrange.Platform.TestSupport.Migrations.AddTestProductOffboardedNotes do
  @moduledoc "The table of `Lagrange.Platform.TestSupport.ProductOffboardedNote`, with its policy and base (`platform/FR-078`, `tenancy/FR-035`)."
  use Ecto.Migration

  def up do
    create table(:test_product_offboarded_notes, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:tenant_id, :uuid, null: false)
      add(:body, :text, null: false)
    end

    create(index(:test_product_offboarded_notes, [:tenant_id, :id]))

    execute(
      ~s{CREATE POLICY lagrange_tenant ON "test_product_offboarded_notes" AS RESTRICTIVE USING ("tenant_id" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid) WITH CHECK ("tenant_id" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid)}
    )

    execute(
      ~s{CREATE POLICY lagrange_tenant_base ON "test_product_offboarded_notes" USING (NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policy p WHERE p.polrelid = '"test_product_offboarded_notes"'::regclass AND p.polpermissive AND p.polname <> 'lagrange_tenant_base')) WITH CHECK (NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policy p WHERE p.polrelid = '"test_product_offboarded_notes"'::regclass AND p.polpermissive AND p.polname <> 'lagrange_tenant_base'))}
    )
  end

  def down do
    drop(table(:test_product_offboarded_notes))
  end
end
