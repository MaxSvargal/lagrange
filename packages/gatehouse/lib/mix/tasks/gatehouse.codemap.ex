defmodule Mix.Tasks.Gatehouse.Codemap do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Writes the codemap's package and context tables to the build directory"
  @moduledoc """
  Writes the codemap's tables, generated from the packages and contexts
  (`testing/FR-301`) through `Gatehouse.Codemap`, to `_build/docs/`. `mix
  gatehouse.brief --codemap` prints them; no doc commits them.

      mix gatehouse.codemap
  """

  use Mix.Task

  @impl Mix.Task
  def run(argv), do: Gatehouse.Codemap.main(argv)
end
