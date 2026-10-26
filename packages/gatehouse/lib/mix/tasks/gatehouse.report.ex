defmodule Mix.Tasks.Gatehouse.Report do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Proposes a home for each gate step from its catches"
  @moduledoc """
  Reads the catch ledger over the last 8 weeks and prints each step's
  catches, runs, seconds and proposed home; it changes no gate.

      mix gatehouse.report
      mix gatehouse.report --since 28 ci-ledger.tsv
  """
  use Mix.Task

  @impl Mix.Task
  def run(args), do: Gatehouse.Report.main(args)
end
