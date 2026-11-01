defmodule MyApp.Repo.Migrations.MoveHostingNames do
  @moduledoc """
  Renames the hosting module names stored in `oban_jobs.worker` and in
  `effect_runs.resource` and `effect_runs.effect` from `Axonn.Hosting.*` and
  `Axonn.Routing.*` to `Lagrange.Hosting.*` (`platform/FR-034`). Only rows
  under an old prefix match, so a rerun changes nothing. The scrape worker's
  completed-pass index is re-pointed at the renamed worker in the same
  transaction, dropped first so a rerun or an earlier re-point is harmless.
  """
  use Ecto.Migration

  @moves [
    {"Axonn.Routing.", "Lagrange.Hosting.Routing."},
    {"Axonn.Hosting.", "Lagrange.Hosting."}
  ]
  @scrape_index "oban_jobs_request_activity_scrape_completed"
  @scrape_worker "Workers.RequestActivityScrapeWorker"

  def up do
    for {from, to} <- @moves, statement <- statements(from, to), do: execute(statement)
    scrape_index("Lagrange.Hosting.")
  end

  def down do
    for {from, to} <- @moves, statement <- statements(to, from), do: execute(statement)
    scrape_index("Axonn.Hosting.")
  end

  defp scrape_index(prefix) do
    drop_if_exists index(:oban_jobs, [:completed_at], name: @scrape_index)

    create index(:oban_jobs, [:completed_at],
             name: @scrape_index,
             where: "worker = '#{prefix}#{@scrape_worker}' AND state = 'completed'"
           )
  end

  defp statements(from, to) do
    for {table, column} <- [
          {"oban_jobs", "worker"},
          {"effect_runs", "resource"},
          {"effect_runs", "effect"}
        ] do
      """
      UPDATE #{table} SET #{column} = '#{to}' || substr(#{column}, #{String.length(from) + 1})
      WHERE starts_with(#{column}, '#{from}')
      """
    end
  end
end
