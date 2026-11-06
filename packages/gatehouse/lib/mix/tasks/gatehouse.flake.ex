defmodule Mix.Tasks.Gatehouse.Flake do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs a test file N times under fresh seeds beside a CPU load"
  @moduledoc """
  Reproduces a flake under load (`testing/FR-1047`): runs the test file, the
  test at a line or a test directory `--repeat` times (default 20) in the
  package it belongs to, each run under a fresh seed, beside `--load` busy
  OS processes per online scheduler (default 2; a fraction such as 0.5 is
  rounded to whole processes, so a shared machine can take less). Prints each run's seed and
  its first failure, then a summary, and fails when any run failed.

      mix gatehouse.flake packages/gatehouse/test/gatehouse/report_test.exs
      mix gatehouse.flake packages/lagrange_engine/test/x_test.exs:73 --repeat 20 --load 0.5
  """
  use Mix.Task

  alias Gatehouse.Tests.Load

  @usage "usage: mix gatehouse.flake PATH[:LINE] [--repeat N] [--load K]"

  @impl Mix.Task
  def run(args) do
    case OptionParser.parse(args, strict: [repeat: :integer, load: :float]) do
      {opts, [path], []} ->
        repeat = Keyword.get(opts, :repeat, 20)
        load = Keyword.get(opts, :load, 2)
        if repeat < 1 or load < 0, do: Mix.raise(@usage)
        flake(path, repeat, load)

      _ ->
        Mix.raise(@usage)
    end
  end

  defp flake(path, repeat, load) do
    shell = Mix.shell()

    result =
      Load.run(path,
        repeat: repeat,
        load: load,
        progress: fn
          {:load, _pids} ->
            schedulers = System.schedulers_online()

            shell.info(
              "#{path}: #{repeat} runs beside #{Load.count(load)} load processes " <>
                "(#{load} x #{schedulers} schedulers)"
            )

          {:run, index, seed, run} ->
            shell.info("run #{index}/#{repeat} seed #{seed}: " <> outcome(run))
        end
      )

    failed = Enum.count(result.runs, &Load.failed?/1)
    summary = "#{repeat} runs, #{failed} #{if failed == 1, do: "failure", else: "failures"}"

    for test <- result.tests,
        do: shell.info("  #{test.failed} of #{repeat}: #{test.test} #{test.file}")

    if failed > 0, do: Mix.raise("gatehouse.flake: " <> summary), else: shell.info(summary)
  end

  defp outcome(%{failures: [first | _]}),
    do: "failed: #{first.test} #{first.file}\n#{first.detail}"

  defp outcome(%{status: 0}), do: "ok"

  defp outcome(%{status: status, tail: tail}),
    do: "failed: exit status #{status}; the output ended:\n#{tail}"
end
