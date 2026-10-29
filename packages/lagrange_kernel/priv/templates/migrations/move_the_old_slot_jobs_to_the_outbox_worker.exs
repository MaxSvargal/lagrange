defmodule MyApp.Repo.Migrations.MoveTheOldSlotJobsToTheOutboxWorker do
  @moduledoc """
  Moves the waiting jobs an old node stored under
  `Lagrange.Effects.Workers.RunEffect` after `MoveJobsToTheOutboxWorker` ran
  (`platform/FR-021`). Ship it one release after that migration.
  """
  use Ecto.Migration

  def up do
    execute("""
    UPDATE oban_jobs SET worker = 'Lagrange.Outbox.Workers.RunEffect'
    WHERE worker = 'Lagrange.Effects.Workers.RunEffect'
      AND state IN ('available', 'scheduled', 'retryable')
    """)
  end

  def down, do: :ok
end
