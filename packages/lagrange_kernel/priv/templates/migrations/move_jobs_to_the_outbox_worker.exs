defmodule MyApp.Repo.Migrations.MoveJobsToTheOutboxWorker do
  @moduledoc """
  Moves the waiting jobs stored under `Lagrange.Effects.Workers.RunEffect` to
  `Lagrange.Outbox.Workers.RunEffect` (`platform/FR-021`). Finished jobs keep
  the old name. `down/0` moves them back before a rollback to an older pin.
  """
  use Ecto.Migration

  @old "Lagrange.Effects.Workers.RunEffect"
  @new "Lagrange.Outbox.Workers.RunEffect"

  def up, do: execute(move(@old, @new))

  def down, do: execute(move(@new, @old))

  defp move(from, to) do
    """
    UPDATE oban_jobs SET worker = '#{to}'
    WHERE worker = '#{from}' AND state IN ('available', 'scheduled', 'retryable')
    """
  end
end
