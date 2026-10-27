defmodule Lagrange.Repo.Migrations.ObanJobsFairFetchIndex do
  @moduledoc """
  The available jobs per queue and tenant key, in fetch order, which
  `Lagrange.Tenancy.FairEngine.fetch_jobs/3` scans (`tenancy/FR-020`).
  `oban_jobs` has no resource to declare it on.
  """
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def up do
    execute("""
    CREATE INDEX CONCURRENTLY IF NOT EXISTS oban_jobs_fair_fetch ON oban_jobs
      (queue, (coalesce(args->>'tenant_id', args->>'tenant', args->>'capture_id', '')),
       priority, scheduled_at, id)
      WHERE state = 'available'
    """)
  end

  def down do
    execute("DROP INDEX CONCURRENTLY IF EXISTS oban_jobs_fair_fetch")
  end
end
