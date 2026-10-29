defmodule Lagrange.Platform.Standalone.Migrations.CreateProjects do
  @moduledoc "The table `Lagrange.Platform.Standalone.Project` reads, for a product with no host project of its own (`platform/FR-008`)."
  use Ecto.Migration

  def change do
    create table(:hosting_projects, primary_key: false) do
      add :id, :uuid, primary_key: true, default: fragment("uuid_generate_v7()")
      add :owner_ref, :text, null: false
      add :name, :text, null: false
    end
  end
end
