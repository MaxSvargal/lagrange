defmodule Mix.Tasks.Gatehouse.Codemap do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Writes or checks the codemap's package and context table"
  @moduledoc """
  Checks the table between the codemap markers in the doc `.gatehouse.exs`
  names under `codemap: [doc: ...]` against the packages and contexts
  (`testing/FR-301`), through `Gatehouse.Codemap`.

      mix gatehouse.codemap           # checks
      mix gatehouse.codemap --write   # rewrites the region, then checks
  """

  use Mix.Task

  @impl Mix.Task
  def run(argv), do: Gatehouse.Codemap.main(argv)
end
