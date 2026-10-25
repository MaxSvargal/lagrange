defmodule Mix.Tasks.Gatehouse.Table do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Writes or checks the gate table in a doc"
  @moduledoc """
  Checks the gate table in the doc `.gatehouse.exs` names under `table:`
  against the configured gates, and that every step declares a fix.

      mix gatehouse.table           # checks
      mix gatehouse.table --write   # rewrites the region, then checks
  """
  use Mix.Task

  @impl Mix.Task
  def run(args), do: Gatehouse.Table.main(args)
end
