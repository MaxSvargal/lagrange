defmodule Mix.Tasks.Gatehouse.Openspec.Status do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Fails when a change's status is missing, unknown or contradicts its tasks"
  @moduledoc """
  Fails when a change's `status:` is missing, outside the configured
  vocabulary, or `draft` with a task ticked.

      mix gatehouse.openspec.status
      mix gatehouse.openspec.status --fix    # applies the configured renames and draft -> in-progress
      mix gatehouse.openspec.status --list   # every offender, with its reason

  `--fix` never fills in a missing status.
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.{Status, Tree}

  @impl Mix.Task
  def run(argv) do
    {opts, _, _} = OptionParser.parse(argv, strict: [fix: :boolean, list: :boolean])
    root = Gatehouse.Config.root()
    settings = Gatehouse.OpenSpec.settings(root)
    rows = Status.rows(Tree.load(root, settings), settings)
    offenders = Enum.reject(rows, &(&1.verdict == :ok))
    offenders = if opts[:fix], do: Status.fix(root, offenders, settings), else: offenders
    lines = Enum.map(offenders, &"  #{&1.file}  #{Status.reason(&1, settings)}")

    if opts[:list], do: Enum.each(lines, &Mix.shell().info(&1))

    case offenders do
      [] ->
        Mix.shell().info("openspec status: #{length(rows)} changes, all stated")

      _ ->
        Mix.raise("""
        #{length(offenders)} of #{length(rows)} changes do not state a usable status:
        #{Enum.join(lines, "\n")}
        Fix: `mix gatehouse.openspec.status --fix` rewrites the mechanical ones; set the rest by hand, one of #{Enum.join(settings[:statuses], " | ")}
        """)
    end
  end
end
