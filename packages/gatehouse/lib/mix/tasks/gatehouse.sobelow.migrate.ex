defmodule Mix.Tasks.Gatehouse.Sobelow.Migrate do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Moves each project's .sobelow-skips into .sobelow-skips.tsv"
  @moduledoc """
  Moves the line-numbered fingerprints of each `sobelow: [projects:]`
  project's `.sobelow-skips` into its `.sobelow-skips.tsv`, keyed by the
  flagged line's text (`testing/FR-946`), and deletes the old file. A reason
  comes from the project's `SOBELOW-SKIPS.md` row naming `file:line`; a row
  left without one fails the `sobelow` step until a person writes it.

      mix gatehouse.sobelow.migrate
  """
  use Mix.Task

  @impl Mix.Task
  def run([]) do
    case Gatehouse.Sobelow.migrate() do
      [] ->
        Mix.shell().info("sobelow: no .sobelow-skips to migrate")

      migrated ->
        for {project, added} <- migrated,
            do: Mix.shell().info("#{project}: #{added} rows into .sobelow-skips.tsv")
    end
  end

  def run(_argv), do: Mix.raise("usage: mix gatehouse.sobelow.migrate")
end
