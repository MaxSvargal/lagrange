defmodule Mix.Tasks.Gatehouse.Openspec.Cited do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Counts requirement ids the source cites and no spec holds"
  @moduledoc """
  Prints, per namespace, the requirement ids tracked source cites and no
  living spec, active change or upstream spec holds (`testing/FR-298`).

      mix gatehouse.openspec.cited
      mix gatehouse.openspec.cited --write   # write today's counts as the `cited:` rows
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.CitedIds

  @impl Mix.Task
  def run(argv) do
    root = Gatehouse.Config.root()
    if "--write" in argv, do: CitedIds.write(root)

    for {namespace, count} <- root |> CitedIds.counts() |> Enum.sort(),
        do: Mix.shell().info("#{namespace}\t#{count}")
  end
end
