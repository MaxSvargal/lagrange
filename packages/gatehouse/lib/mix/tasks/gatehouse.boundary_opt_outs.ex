defmodule Mix.Tasks.Gatehouse.BoundaryOptOuts do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Counts boundary opt-outs against their baseline"

  @moduledoc """
  Count the modules that opt out of the boundary checker and check the count
  against its baseline (`verification/FR-057`). From the repository root:

      mix gatehouse.boundary_opt_outs
      mix gatehouse.boundary_opt_outs --write

  With no flag it lists each opt-out and reports (exit 0) when an app counts
  more than its row in the `boundary:` baseline, naming the
  opt-outs `HEAD` does not hold, and fails on the row of an app that is
  gone. `--write` lowers rows, never raises one, and drops the rows of gone
  apps; a raise is a hand edit.
  """
  use Mix.Task

  @requirements ["app.config"]

  @impl Mix.Task
  def run(argv), do: Gatehouse.BoundaryOptOuts.main(argv, Gatehouse.Config.root())
end
