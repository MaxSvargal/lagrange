defmodule Mix.Tasks.Gatehouse.Affected do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs the tests whose source closure a diff reaches"
  @moduledoc """
  Runs the selected test files in the lanes of the `tests: [lanes:]` table.

      mix gatehouse.affected               # every test with no recorded pass
      mix gatehouse.affected --since REF   # every test whose closure changed since REF
      mix gatehouse.affected --since-base  # the same since the base's fork
      mix gatehouse.affected --since-base --unpassed  # those with no recorded pass or skip
      mix gatehouse.affected --gate        # adds the table's gate lanes to the pool
      mix gatehouse.affected --gate-name prepush  # lane totals and ten serial rows
      mix gatehouse.affected --explain     # prints why each test was selected
      mix gatehouse.affected --dry-run     # prints the selection and runs nothing
      mix gatehouse.affected --prune       # drops recorded passes older than 30 days

  `--since-base` takes the base `mix gatehouse.run --base`, `GATEHOUSE_BASE`
  or `base:` in `.gatehouse.exs` names, prints `base: BASE (fork SHA)` and
  selects by the diff from that fork. With no fork it prints
  `base: BASE, no fork: REASON` and selects every test. It and `--since`
  together are a usage error.

  `--unpassed` with `--since` or `--since-base` (also with no fork) drops
  each selected file whose key has a recorded pass or whole-file skip; the
  count line says how many, and `--explain` prints each dropped file with
  `recorded pass` or `recorded skip` (`testing/FR-1504`). Alone it selects
  what no flag selects.
  """
  use Mix.Task

  @impl Mix.Task
  def run(args), do: Gatehouse.Tests.Lanes.affected(args)
end
