defmodule Mix.Tasks.Gatehouse.BoundaryCoverage do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Names Mix projects that do not run the boundary compiler"

  @moduledoc """
  List the Mix projects with a `lib` that neither enable the boundary compiler
  nor hold an exemption row with a reason (`verification/FR-090`). From the
  repository root:

      mix gatehouse.boundary_coverage

  Exits non-zero when a project is uncovered, a row has no reason or a row
  names a project that is covered.
  """
  use Mix.Task

  @requirements ["app.config"]

  @impl Mix.Task
  def run(_argv) do
    case Gatehouse.BoundaryCoverage.verdict() do
      {:ok, report} ->
        IO.puts(report)

      {:error, report} ->
        IO.puts(report)
        exit({:shutdown, 1})
    end
  end
end
