defmodule Mix.Tasks.Gatehouse.Reach.Replay do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Checks the node selection against injected faults"
  @moduledoc """
  Injects a fault that raises at the start of every clause of `N` functions
  drawn with seed `S` from the nodes the tests reach, runs the test files the
  module-level closure selects for each, runs again alone under the same
  fault each failing test file the node selection did not select, and fails
  on every one that fails again (`testing/FR-1298`). One that passes its
  second run is printed as not repeated. Every file it changes is written
  back, by a guard process too when the replay is killed; a tree with a
  changed or untracked file is refused (`testing/FR-1357`).

      mix gatehouse.reach.replay --count 20 --seed 7 [--timeout MS] [--baseline-timeout MS]

  Each run of `mix test` has a time limit, as in `mix gatehouse.mutate`: the
  run without a fault `--baseline-timeout` (30 minutes), each fault's run
  `--timeout`, by default ten times the run without a fault and at least 30
  seconds. A fault's run that times out runs again over its unselected test
  files only; when that times out too, the replay fails, since it cannot show
  the fault has no miss.
  """
  use Mix.Task

  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.ReachReplay
  alias Gatehouse.Tests.Store

  @switches [count: :integer, seed: :integer, timeout: :integer, baseline_timeout: :integer]
  @usage "usage: mix gatehouse.reach.replay --count N --seed S [--timeout MS] [--baseline-timeout MS]"

  @impl Mix.Task
  def run(args) do
    {flags, _rest} = OptionParser.parse!(args, strict: @switches)
    count = flags[:count] || Mix.raise(@usage)
    seed = flags[:seed] || Mix.raise(@usage)
    root = Gatehouse.Config.root()
    cache = Affected.cache(Store.default(root))
    opts = [cache: cache] ++ Keyword.take(flags, [:timeout, :baseline_timeout])

    report = ReachReplay.run(root, count, seed, opts)

    for run <- report.runs, do: Mix.shell().info(run_line(run))

    for cause <- report.invalid,
        do: Mix.shell().info("  skipped: #{cause}, the fault does not compile")

    for {cause, test} <- report.not_repeated,
        do:
          Mix.shell().info(
            "  not repeated: #{cause}  failed #{test}, not selected, passed when run again"
          )

    for {cause, test} <- report.misses,
        do: Mix.shell().error("  miss: #{cause}  failed #{test}, not selected")

    for {cause, tests} <- report.timed_out,
        test <- tests,
        do:
          Mix.shell().error(
            "  timed out: #{cause}  #{test}, not selected, did not finish in #{report.timeout} ms"
          )

    misses = length(report.misses)
    timed_out = length(report.timed_out)

    summary =
      "gatehouse.reach.replay: #{length(report.functions)} function(s), #{misses} miss(es)"

    if misses > 0 or timed_out > 0 do
      Mix.raise(summary <> if(timed_out > 0, do: ", #{timed_out} timed out", else: ""))
    end

    Mix.shell().info(summary)
  end

  defp run_line(%{failed: :timeout, open: {open, again}} = run),
    do:
      "  #{run.cause} - #{run.run} run, #{run.selected} selected, timed out; #{again(open, again)}"

  defp run_line(run),
    do: "  #{run.cause} - #{run.run} run, #{run.selected} selected, #{length(run.failed)} failed"

  defp again(open, :timeout), do: "the #{open} unselected timed out again"
  defp again(open, []), do: "the #{open} unselected passed"
  defp again(open, failed), do: "#{length(failed)} of the #{open} unselected failed"
end
