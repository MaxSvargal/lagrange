defmodule Mix.Tasks.Gatehouse.Reach.Replay do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Checks the node selection against injected faults"
  @moduledoc """
  Injects a fault that raises at the start of every clause of `N` functions
  drawn with seed `S` from the nodes the tests reach. For each it runs the test
  files that the module-level closure selects and the node selection does not,
  at most `K` of them, runs those that fail again with and without the fault,
  and fails on every one that fails again and passes without it
  (`testing/FR-1298`). One that passes its second run is printed as not
  repeated. Every file it changes
  is written back, by a guard process too when the replay is killed; a tree
  with a changed or untracked file is refused (`testing/FR-1357`).

      mix gatehouse.reach.replay --count 20 --seed 7 [--tests K] [--minutes M] [--timeout MS]

  No fault starts after `M` minutes (25); `K` is 40. Each run of `mix test`
  has a time limit, `--timeout` (5 minutes). When a run times out, the replay
  fails, since it cannot show the fault has no miss.
  """
  use Mix.Task

  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.ReachReplay
  alias Gatehouse.Tests.Store

  @switches [
    count: :integer,
    seed: :integer,
    tests: :integer,
    minutes: :integer,
    timeout: :integer
  ]
  @usage "usage: mix gatehouse.reach.replay --count N --seed S [--tests K] [--minutes M] [--timeout MS]"

  @impl Mix.Task
  def run(args) do
    {flags, _rest} = OptionParser.parse!(args, strict: @switches)
    count = flags[:count] || Mix.raise(@usage)
    seed = flags[:seed] || Mix.raise(@usage)
    root = Gatehouse.Config.root()
    cache = Affected.cache(Store.default(root))
    each = &Mix.shell().info(run_line(&1))
    opts = [cache: cache, each: each] ++ Keyword.take(flags, [:timeout, :tests, :minutes])

    report = ReachReplay.run(root, count, seed, opts)

    for cause <- report.invalid,
        do: Mix.shell().info("  skipped: #{cause}, the fault does not compile")

    for {cause, test} <- report.not_repeated,
        do:
          Mix.shell().info(
            "  not repeated: #{cause}  failed #{test}, not selected, passed when run again"
          )

    for {cause, test} <- report.broken,
        do: Mix.shell().info("  fails without the fault too: #{cause}  #{test}")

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

  defp run_line(run) do
    outcome = if is_list(run.failed), do: "#{length(run.failed)} failed", else: "timed out"

    "  #{run.cause} - #{run.reached} reached, #{run.selected} selected, " <>
      "#{run.run} run, #{outcome}"
  end
end
