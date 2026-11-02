defmodule MyApp.Repo.Migrations.MoveTheOldNodeHostingNames do
  @moduledoc """
  The contraction of `MoveHostingNames`, one release later (`platform/FR-034`):
  renames the `Axonn.Hosting.*` and `Axonn.Routing.*` names an old node stored
  during the rolling deploy. Idempotent; it has no `down/0` because the old
  names are gone once it runs.
  """
  use Ecto.Migration

  @moves [
    {"Axonn.Routing.", "Lagrange.Hosting.Routing."},
    {"Axonn.Hosting.", "Lagrange.Hosting."}
  ]

  def up do
    for {from, to} <- @moves,
        {table, column} <- [
          {"oban_jobs", "worker"},
          {"effect_runs", "resource"},
          {"effect_runs", "effect"}
        ] do
      execute("""
      UPDATE #{table} SET #{column} = '#{to}' || substr(#{column}, #{String.length(from) + 1})
      WHERE starts_with(#{column}, '#{from}')
      """)
    end
  end

  def down, do: :ok
end
