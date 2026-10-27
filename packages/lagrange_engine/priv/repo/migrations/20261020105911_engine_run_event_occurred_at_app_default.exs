defmodule Lagrange.Repo.Migrations.EngineRunEventOccurredAtAppDefault do
  @moduledoc """
  Drops the database default of `engine_run_events.occurred_at`: the engine's
  clock sets it. Only the default changes, because a view reads the column.
  """

  use Ecto.Migration

  def up do
    execute("ALTER TABLE engine_run_events ALTER COLUMN occurred_at DROP DEFAULT")
  end

  def down do
    execute(
      "ALTER TABLE engine_run_events ALTER COLUMN occurred_at SET DEFAULT (now() AT TIME ZONE 'utc')"
    )
  end
end
