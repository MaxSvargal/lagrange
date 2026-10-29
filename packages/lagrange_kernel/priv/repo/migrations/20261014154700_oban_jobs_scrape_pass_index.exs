defmodule Lagrange.Repo.Migrations.ObanJobsScrapePassIndex do
  @moduledoc """
  The scrape worker's completed passes, which `last_pass/0` and
  `failed_since_last_pass?/0` read. `oban_jobs` has no resource to declare it on.
  """
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def up do
    create index(:oban_jobs, [:completed_at],
             name: "oban_jobs_request_activity_scrape_completed",
             where:
               "worker = 'Axonn.Sandbox.Workers.RequestActivityScrapeWorker' AND state = 'completed'",
             concurrently: true
           )
  end

  def down do
    drop_if_exists index(:oban_jobs, [:completed_at],
                     name: "oban_jobs_request_activity_scrape_completed",
                     concurrently: true
                   )
  end
end
