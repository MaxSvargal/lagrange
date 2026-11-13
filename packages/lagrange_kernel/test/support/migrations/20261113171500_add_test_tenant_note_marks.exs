defmodule Lagrange.Platform.TestSupport.Migrations.AddTestTenantNoteMarks do
  @moduledoc "The table of `Lagrange.Platform.TestSupport.TenantNoteMark`, a tenant child of `tenant_notes`, with its policy (`platform/FR-078`)."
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
      ~s{CREATE POLICY lagrange_tenant ON "test_tenant_note_marks" USING ("tenant_id" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid) WITH CHECK ("tenant_id" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid)}
    )
  end

  def down do
    drop(table(:test_tenant_note_marks))
  end
end
