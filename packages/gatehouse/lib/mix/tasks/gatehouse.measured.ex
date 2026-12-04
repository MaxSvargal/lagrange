defmodule Mix.Tasks.Gatehouse.Measured do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Records a measurement in the year file and on the measurements page"
  @moduledoc """
  Writes the record `MEASURED DATE: LINE` under HEADING of
  `docs/measurements/<year>.md` and puts its first line in place of the
  heading's line on `docs/agents/measurements.md`, so the page keeps the
  newest line per heading (`gates/FR-023`). Fails naming the heading,
  with no file changed, when the page has no such heading.

      mix gatehouse.measured "A no-op root compile (`testing/FR-1053`)" 2026-11-16 "9.26 s to 1.71 s."
  """
  use Mix.Task

  @impl Mix.Task
  def run([heading, date, line]) do
    case Gatehouse.Measured.record(Gatehouse.Config.root(), heading, date, line) do
      :ok -> Mix.shell().info("measured: #{heading}: #{date}")
      {:error, reason} -> Mix.raise("gatehouse.measured: " <> reason)
    end
  end

  def run(_argv), do: Mix.raise("gatehouse.measured: give HEADING DATE LINE")
end
