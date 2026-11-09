defmodule Mix.Tasks.Gatehouse.Report do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Proposes a home for each gate step from its catches"
  @moduledoc """
  Reads the catch ledger over the last 8 weeks and prints each step's
  catches, runs, seconds and proposed home; it changes no gate.

  With `--friction` it lists the top causes of friction over the last 7
  days instead: each refusal key of the friction ledger and each failed
  gate step, with its count, branches, repeats on one head and fix line
  (`verification/FR-1107`). `--transcripts DIR` adds the harness's own
  refusals counted from the session files under DIR.

      mix gatehouse.report
      mix gatehouse.report --since 28 ci-ledger.tsv
      mix gatehouse.report --friction [--since 7] [--transcripts DIR]
  """
  use Mix.Task

  @impl Mix.Task
  def run(args), do: Gatehouse.Report.main(args)
end
