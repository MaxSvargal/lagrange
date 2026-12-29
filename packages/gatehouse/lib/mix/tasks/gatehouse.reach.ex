defmodule Mix.Tasks.Gatehouse.Reach do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints what the node closure of each test reaches"
  @moduledoc """
  Prints figures of the node closure (`testing/FR-1296`) over the test files
  not tagged `closure: :tree`.

      mix gatehouse.reach --compare   # each test and file in a node closure, not in the module closure
      mix gatehouse.reach --stats     # p10, p50, p90 and max of the own reach and the full closure
      mix gatehouse.reach --unresolved  # each place that lists modules or evaluates a text

  `--compare` prints the pairs the node graph adds over the files the module
  graph scans, then counts the pairs that pass through a file the module
  graph does not scan (a file evaluated as code is a leaf there) and names
  each such file. `--unresolved` prints the places no link can follow
  (`testing/FR-12205`); `--stats` ends with their number and the number of
  files with no compiler record.
  """
  use Mix.Task

  alias Gatehouse.CodeLinks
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
        report = ReachReport.compare(nodes, Closure.build(root, mode: :module, cache: cache))
        for {test, file} <- report.pairs, do: Mix.shell().info("#{test}  #{file}")
        Mix.shell().info("gatehouse.reach: #{length(report.pairs)} pair(s)")

        if report.through > 0 do
          Mix.shell().info(
            "gatehouse.reach: #{report.through} more pair(s) through files " <>
              "the module closure does not scan (tests crossing each):"
          )

          for {file, n} <- report.files, do: Mix.shell().info("  #{n}  #{file}")
        end

      "--stats" in args ->
        links = CodeLinks.graph(nodes, [])

        for line <-
              ReachReport.stats(nodes) ++
                [
                  "files with no compiler record: #{MapSet.size(links.unrecorded)}",
                  "unresolved places: #{length(links.unresolved)}"
                ],
            do: Mix.shell().info(line)

      "--unresolved" in args ->
        for line <- CodeLinks.graph(nodes, []).unresolved, do: Mix.shell().info(line)

      true ->
        Mix.raise("usage: mix gatehouse.reach --compare | --stats | --unresolved")
    end
  end
end
