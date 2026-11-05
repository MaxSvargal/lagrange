defmodule Lagrange.TestKitWeb.Migrations.AddSurfaceCrates do
  @moduledoc "The table of the fixture product's crates (`testing/FR-1013`)."
  use Ecto.Migration

  def change do
    create table(:surface_crates, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:label, :text, null: false)
      add(:owner_id, :uuid)
      add(:archived, :boolean, null: false, default: false)
    end
  end
end
