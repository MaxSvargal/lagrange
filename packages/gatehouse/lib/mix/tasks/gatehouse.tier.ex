defmodule Mix.Tasks.Gatehouse.Tier do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Holds a product's internal framework references under a ceiling"

  @moduledoc """
  Counts the framework modules a product names that are neither public nor
  extension tier, against the count its ceiling file holds
  (`testing/FR-293`). From the product's root:

      mix gatehouse.tier --ceiling openspec/internal-framework-references.ceiling

  Fails when the count rises past the ceiling, naming each newly named
  module and its file, or when the ceiling file is missing. A lower count
  passes and prints the ceiling to commit.

      mix gatehouse.tier --consumers   # the untagged modules this product names, and where

  It prints and changes nothing (`platform/FR-092`).
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _} =
      OptionParser.parse!(argv, strict: [ceiling: :string, consumers: :boolean])

    if opts[:consumers],
      do: IO.puts(Gatehouse.Tier.consumers_report(Gatehouse.Config.root())),
      else: check(opts[:ceiling] || Mix.raise("mix gatehouse.tier needs --ceiling <file>"))
  end

  defp check(ceiling) do
    case Gatehouse.Tier.verdict(Gatehouse.Config.root(), ceiling) do
      {:ok, report} ->
        IO.puts(report)

      {:error, report} ->
        IO.puts(report)
        exit({:shutdown, 1})
    end
  end
end
