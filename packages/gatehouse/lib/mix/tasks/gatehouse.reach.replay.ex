defmodule Mix.Tasks.Gatehouse.Reach.Replay do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Checks the node selection against injected faults"
  @moduledoc """
  Injects a fault that raises at the start of every clause of `N` functions
  drawn with seed `S` from the nodes the tests reach, runs the test files the
  module-level closure selects for each, and fails on every failing test file
  the node selection did not select (`testing/FR-1298`). Every file it
  changes is written back.

      mix gatehouse.reach.replay --count 20 --seed 7
  """
  use Mix.Task

  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.ReachReplay
  alias Gatehouse.Tests.Store

  @switches [count: :integer, seed: :integer]

  @impl Mix.Task
  def run(args) do
    {flags, _rest} = OptionParser.parse!(args, strict: @switches)
    count = flags[:count] || Mix.raise("usage: mix gatehouse.reach.replay --count N --seed S")
    seed = flags[:seed] || Mix.raise("usage: mix gatehouse.reach.replay --count N --seed S")
    root = Gatehouse.Config.root()

    report = ReachReplay.run(root, count, seed, cache: Affected.cache(Store.default(root)))

    for cause <- report.invalid,
        do: Mix.shell().info("  skipped: #{cause}, the fault does not compile")

    for {cause, test} <- report.misses,
        do: Mix.shell().error("  miss: #{cause}  failed #{test}, not selected")

    misses = length(report.misses)

    Mix.shell().info(
      "gatehouse.reach.replay: #{length(report.functions)} function(s), #{misses} miss(es)"
    )

    if misses > 0, do: Mix.raise("gatehouse.reach.replay: #{misses} miss(es)")
  end
end
