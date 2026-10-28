defmodule Mix.Tasks.Gatehouse.Tier do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Holds a product's references to internal framework modules under a ceiling"

  @moduledoc """
  Counts the framework modules a product names that are neither public nor
  extension tier, against the count its ceiling file holds
  (`testing/FR-293`). From the product's root:

      mix gatehouse.tier --ceiling openspec/internal-framework-references.ceiling

  Fails when the count rises past the ceiling, naming each newly named
  module and its file, or when the ceiling file is missing. A lower count
  passes and prints the ceiling to commit.
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _} = OptionParser.parse!(argv, strict: [ceiling: :string])
    ceiling = opts[:ceiling] || Mix.raise("mix gatehouse.tier needs --ceiling <file>")

    case Gatehouse.Tier.verdict(Gatehouse.Config.root(), ceiling) do
      {:ok, report} ->
        IO.puts(report)

      {:error, report} ->
        IO.puts(report)
        exit({:shutdown, 1})
    end
  end
end
