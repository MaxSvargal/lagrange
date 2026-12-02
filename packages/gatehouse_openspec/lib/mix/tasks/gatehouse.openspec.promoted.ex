defmodule Mix.Tasks.Gatehouse.Openspec.Promoted do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Rewrites promotion ledger paths into an upstream to scenario ids"
  @moduledoc """
  Rewrites each promotion ledger row whose live test lives under an
  `upstream:` root to the scenario id that test keys (`testing/FR-943`).
  Rows whose test keys no id are listed and left.

      mix gatehouse.openspec.promoted --rekey
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.PromotedPointers

  @impl Mix.Task
  def run(argv) do
    unless "--rekey" in argv, do: Mix.raise("usage: mix gatehouse.openspec.promoted --rekey")

    {rekeyed, left} = PromotedPointers.rekey(Gatehouse.Config.root())

    for row <- rekeyed,
        do: Mix.shell().info("rekeyed #{row.change} #{row.test}: #{row.from} -> #{row.to}")

    for row <- left,
        do: Mix.shell().info("left #{row.change} #{row.test}: #{row.live} keys no scenario id")

    Mix.shell().info("#{length(rekeyed)} rekeyed, #{length(left)} left")
  end
end
