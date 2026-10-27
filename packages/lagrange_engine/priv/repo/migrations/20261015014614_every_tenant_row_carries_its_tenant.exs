defmodule Lagrange.Repo.Migrations.EveryTenantRowCarriesItsTenant do
  @moduledoc """
  Release N of `tenancy/FR-016`: the six run children gain a nullable
  `tenant_id` with an unvalidated `CHECK (tenant_id IS NOT NULL)`, so new rows
  are held to it while old rows are filled by
  `Lagrange.Tenancy.Workers.BackfillContentKey`. The release after this one
  validates the check and sets `NOT NULL`
  (`TenantContentNotNull`).
  """

  use Ecto.Migration

  @tables ~w(
    engine_run_walls engine_stages engine_run_cursors engine_run_events
    engine_run_directives engine_stage_tool_counts
  )

  def up do
    for table <- @tables do
      alter table(table) do
        add :tenant_id, :uuid
      end

      execute(
        "ALTER TABLE #{table} ADD CONSTRAINT #{table}_tenant_id_present " <>
          "CHECK (tenant_id IS NOT NULL) NOT VALID"
      )

      execute("""
      INSERT INTO oban_jobs (state, queue, worker, args, meta, tags, errors, attempt, max_attempts, priority)
      VALUES ('available', 'content_backfill', 'Lagrange.Tenancy.Workers.BackfillContentKey',
              '{"table": "#{table}"}', '{}', '{}', '{}', 0, 20, 0)
      """)
    end
  end

  def down do
    for table <- Enum.reverse(@tables) do
      execute("ALTER TABLE #{table} DROP CONSTRAINT IF EXISTS #{table}_tenant_id_present")

      alter table(table) do
        remove :tenant_id
      end
    end
  end
end
