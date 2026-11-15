defmodule Mix.Tasks.Gatehouse.Reach do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints what the node closure of each test reaches"
  @moduledoc """
  Prints figures of the node closure (`testing/FR-1296`) over the test files
  not tagged `closure: :tree`.

      mix gatehouse.reach --compare   # each test and file in a node closure, not in the module closure
      mix gatehouse.reach --stats     # p10, p50, p90 and max of the own reach and the full closure
  """
  use Mix.Task

  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.ReachReport
  alias Gatehouse.Tests.Store

  @impl Mix.Task
  def run(args) do
    root = Gatehouse.Config.root()
    cache = Affected.cache(Store.default(root))
    nodes = Closure.build(root, mode: :node, cache: cache)

    cond do
      "--compare" in args ->
        pairs = ReachReport.compare(nodes, Closure.build(root, cache: cache))
        for {test, file} <- pairs, do: Mix.shell().info("#{test}  #{file}")
        Mix.shell().info("gatehouse.reach: #{length(pairs)} pair(s)")

      "--stats" in args ->
        for line <- ReachReport.stats(nodes), do: Mix.shell().info(line)

      true ->
        Mix.raise("usage: mix gatehouse.reach --compare | --stats")
    end
  end
end
