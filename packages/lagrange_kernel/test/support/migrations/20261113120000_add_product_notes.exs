defmodule Lagrange.Platform.TestSupport.Migrations.AddProductNotes do
  @moduledoc """
  The table of `Lagrange.Platform.TestSupport.ProductNote` (`platform/FR-248`).
  Its policy is created by the test that configures the resource's domain, so
  no other test reads it as a policy no resource declares.
  """
  use Ecto.Migration

  def up do
    create table(:product_notes, primary_key: false) do
      add(:id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true)
      add(:tenant_id, :uuid, null: false)
      add(:body, :text, null: false)
    end

    create(index(:product_notes, [:tenant_id]))
  end

  def down do
    drop(table(:product_notes))
  end
end
