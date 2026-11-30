defmodule Mix.Tasks.Gatehouse.MigrationReport do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Measures the test files a diff migrates, base against tip"
  @moduledoc """
  Reports, for the test files a diff changes, adds or removes, per file and in total, their lines,
  tests, assertion lines, median seconds over three runs, failed runs and surviving mutants on the
  base tree and the tip tree, and writes the table to `migration.report` (`testing/FR-1623`,
  `Gatehouse.Tests.MigrationReport`). It exits 1 naming each file whose tip median is more than 5
  percent above its base median, that failed in a run, or that lets more mutants survive.

      mix gatehouse.migration_report --base dev1/main [--files GLOB] [--out PATH]

  `--out` names the file written (default `migration.report`). A change whose `.openspec.yaml` says `migration: tests` lands only with the hash of a green
  report of its tip tree in a `Migration-Report:` trailer of its last commit: commit the report as
  `openspec/changes/ID/migration.report` in a commit of its own, so the tree it names is that commit's parent.
  """
  use Mix.Task

  alias Gatehouse.Tests.MigrationReport

  @impl Mix.Task
  def run(args) do
    {opts, _rest} =
      OptionParser.parse!(args,
        strict: [base: :string, files: :keep, root: :string, out: :string]
      )

    base =
      opts[:base] || Mix.raise("usage: mix gatehouse.migration_report --base REF [--files GLOB]")

    root = opts[:root] || Gatehouse.Config.root()
    files = Keyword.get_values(opts, :files)

    run_opts =
      [base: base] ++
        if(files == [], do: [], else: [files: files]) ++
        if(opts[:out], do: [report: opts[:out]], else: [])

    case MigrationReport.run(root, run_opts) do
      {:ok, report} ->
        Mix.shell().info("migration report green, hash #{report.hash} (migration.report)")

      {:error, message, report} ->
        Mix.raise("#{message}\nhash #{report.hash} (migration.report)")

      {:error, message} ->
        Mix.raise("gatehouse.migration_report: #{message}")
    end
  end
end
