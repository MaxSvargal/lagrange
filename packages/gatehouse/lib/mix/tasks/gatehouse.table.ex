defmodule Mix.Tasks.Gatehouse.Table do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Writes the gate table to the build directory, failing on a step with no fix"
  @moduledoc """
  Writes the gate table of the configured gates to `_build/docs/` and fails
  on a step that declares no fix. `mix gatehouse.brief --gates` prints the
  table; no doc commits it.

      mix gatehouse.table
  """
  use Mix.Task

  @impl Mix.Task
  def run(args), do: Gatehouse.Table.main(args)
end
