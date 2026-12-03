defmodule Mix.Tasks.Gatehouse.Surface do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Checks each package's surface against its baseline and ceiling"
  @moduledoc """
  Reports each package's surface past `surface.baseline` and
  `options.ceiling`, and fails on a baseline row that no longer holds
  (`platform/FR-040`, `testing/FR-303`).

      mix gatehouse.surface
      mix gatehouse.surface --write   # rewrite each baseline and ceiling to the measure
      mix gatehouse.surface --drop-stale   # drop the baseline rows that no longer hold, nothing else
      mix gatehouse.surface --bump PRODUCT   # record the head of PRODUCT's branch as its commit
  """
  use Mix.Task

  @impl Mix.Task
  def run(["--bump", product]),
    do: Gatehouse.PackageSurface.bump(product, Gatehouse.Config.root())

  def run(args), do: Gatehouse.PackageSurface.main(args, Gatehouse.Config.root())
end
