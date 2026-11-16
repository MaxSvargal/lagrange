defmodule Lagrange.Platform.TestSupport.Migrations.AddTestTenantNoteMarks do
  @moduledoc "The table of `Lagrange.Platform.TestSupport.TenantNoteMark`, a tenant child of `tenant_notes`, with its policy and base (`platform/FR-078`, `platform/FR-248`)."
  use Ecto.Migration

  def up do
    create table(:test_tenant_note_marks, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:tenant_id, :uuid, null: false)
      add(:note_id, references(:tenant_notes, type: :uuid, on_delete: :delete_all), null: false)
      add(:points, :bigint, null: false)
    end

    create(index(:test_tenant_note_marks, [:tenant_id]))
    create(index(:test_tenant_note_marks, [:note_id]))

    execute(
      ~s{CREATE POLICY lagrange_tenant ON "test_tenant_note_marks" AS RESTRICTIVE USING ("tenant_id" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid) WITH CHECK ("tenant_id" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid)}
    )

    execute(
      ~s{CREATE POLICY lagrange_tenant_base ON "test_tenant_note_marks" USING (NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policy p WHERE p.polrelid = '"test_tenant_note_marks"'::regclass AND p.polpermissive AND p.polname <> 'lagrange_tenant_base')) WITH CHECK (NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policy p WHERE p.polrelid = '"test_tenant_note_marks"'::regclass AND p.polpermissive AND p.polname <> 'lagrange_tenant_base'))}
    )
  end

  def down do
    drop(table(:test_tenant_note_marks))
  end
end
