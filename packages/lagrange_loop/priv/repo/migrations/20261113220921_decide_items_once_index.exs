defmodule Lagrange.Loop.Repo.Migrations.DecideItemsOnceIndex do
  @moduledoc """
  The unique index on an open item's target, built without locking the
  table the serving release writes.
  """

  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def up do
    create(
      unique_index(:items, [:repo_root, :target],
        name: "items_open_target_index",
        where: "(closed_at IS NULL)",
        concurrently: true
      )
    )
  end

  def down do
    drop_if_exists(unique_index(:items, [:repo_root, :target], name: "items_open_target_index"))
  end
end
