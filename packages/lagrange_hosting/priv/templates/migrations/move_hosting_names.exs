defmodule MyApp.Repo.Migrations.MoveHostingNames do
  @moduledoc """
  Renames the hosting module names stored in `oban_jobs.worker` and in
  `effect_runs.resource` and `effect_runs.effect` from `Axonn.Hosting.*` and
  `Axonn.Routing.*` to `Lagrange.Hosting.*` (`platform/FR-034`). Only rows
  under an old prefix match, so a rerun changes nothing.
  """
  use Ecto.Migration

  @moves [{"Axonn.Routing.", "Lagrange.Hosting.Routing."}, {"Axonn.Hosting.", "Lagrange.Hosting."}]

  def up, do: for({from, to} <- @moves, statement <- statements(from, to), do: execute(statement))

  def down, do: for({from, to} <- @moves, statement <- statements(to, from), do: execute(statement))

  defp statements(from, to) do
    for {table, column} <- [{"oban_jobs", "worker"}, {"effect_runs", "resource"}, {"effect_runs", "effect"}] do
      """
      UPDATE #{table} SET #{column} = '#{to}' || substr(#{column}, #{String.length(from) + 1})
      WHERE starts_with(#{column}, '#{from}')
      """
    end
  end
end
