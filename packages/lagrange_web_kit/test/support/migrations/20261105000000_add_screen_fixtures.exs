defmodule LagrangeWeb.Test.Migrations.AddScreenFixtures do
  @moduledoc "The tables of the screen tests' units and items (`web-shell/FR-425`, `web-shell/FR-426`)."
  use Ecto.Migration

  def change do
    create table(:screen_units, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:title, :text, null: false)
      add(:hidden, :boolean, null: false, default: false)
    end

    create table(:screen_items, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:name, :text, null: false)
      add(:price, :decimal)
      add(:owner_id, :uuid)
      add(:archived, :boolean, null: false, default: false)
      add(:unit_id, references(:screen_units, type: :uuid, on_delete: :nilify_all))
    end
  end
end
