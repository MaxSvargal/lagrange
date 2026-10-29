defmodule Lagrange.Repo.Migrations.MoveTheScrapePassIndex do
  @moduledoc """
  The scrape worker's completed-pass index, re-pointed at the worker's
  hosting name: its predicate names the worker, which moved.
  """
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  @name "oban_jobs_request_activity_scrape_completed"

  def up, do: recreate("Axonn.Hosting.Workers.RequestActivityScrapeWorker")

  def down, do: recreate("Axonn.Sandbox.Workers.RequestActivityScrapeWorker")

  defp recreate(worker) do
    drop_if_exists index(:oban_jobs, [:completed_at], name: @name, concurrently: true)

    create index(:oban_jobs, [:completed_at],
             name: @name,
             where: "worker = '#{worker}' AND state = 'completed'",
             concurrently: true
           )
  end
end
