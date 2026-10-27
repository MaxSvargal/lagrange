defmodule Lagrange.Repo.Migrations.TenantContentNotNull do
  @moduledoc """
  Release N+1 of `tenancy/FR-016`: per table, fills any `tenant_id` still null
  from its run, validates the check `EveryTenantRowCarriesItsTenant` added, sets
  `NOT NULL` (which Postgres proves from the validated check without a second
  scan), and drops the check.

  The fill is a no-op once `Lagrange.Tenancy.Workers.BackfillContentKey` has
  finished; deployed in the same release as `EveryTenantRowCarriesItsTenant`,
  it does the backfill itself, a batch per statement, so `VALIDATE` never meets
  a null.
  """

  use Ecto.Migration

  @disable_ddl_transaction true

  @batch 5_000

  @tables %{
    "engine_run_walls" => "id",
    "engine_stages" => "id",
    "engine_run_cursors" => "run_id",
    "engine_run_events" => "id",
    "engine_run_directives" => "id",
    "engine_stage_tool_counts" => "id"
  }

  def up, do: run(fn sql, params -> repo().query!(sql, params) end)

  def down do
    for table <- tables() do
      execute("ALTER TABLE #{table} ALTER COLUMN tenant_id DROP NOT NULL")
    end
  end

  @doc false
  def run(query) do
    for table <- tables() do
      fill(table, query)
      Enum.each(statements(table), &query.(&1, []))
    end

    :ok
  end

  @doc false
  def statements, do: Enum.flat_map(tables(), &statements/1)

  defp statements(table) do
    [
      "ALTER TABLE #{table} VALIDATE CONSTRAINT #{table}_tenant_id_present",
      "ALTER TABLE #{table} ALTER COLUMN tenant_id SET NOT NULL",
      "ALTER TABLE #{table} DROP CONSTRAINT #{table}_tenant_id_present"
    ]
  end

  defp fill(table, query) do
    pk = Map.fetch!(@tables, table)

    %{num_rows: count} =
      query.(
        """
        UPDATE #{table} AS t SET tenant_id = r.tenant_id
        FROM engine_runs AS r
        WHERE r.id = t.run_id
          AND t.#{pk} IN (
            SELECT #{pk} FROM #{table} WHERE tenant_id IS NULL ORDER BY #{pk} LIMIT $1
          )
        """,
        [@batch]
      )

    if count == @batch, do: fill(table, query), else: :ok
  end

  defp tables, do: @tables |> Map.keys() |> Enum.sort()
end
