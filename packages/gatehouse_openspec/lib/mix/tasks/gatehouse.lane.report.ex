defmodule Mix.Tasks.Gatehouse.Lane.Report do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Writes and prints a lane's hand-back report from its state"
  @moduledoc """
  Writes the hand-back report of the lane at PATH (the checkout this runs
  in when none is given) and prints it (`coding-loop/FR-153`), as
  `Gatehouse.OpenSpec.Lane.report/1` derives it from git and the verdict
  record: head, base, commits, uncommitted paths, the tasks the lane ticked
  with their evidence lines, the ids its diff adds, the verdicts and the
  notes. It needs nothing from the lane's agent, so it reads a lane whose
  last call was refused. `--json` prints the file's JSON.

      mix gatehouse.lane.report
      mix gatehouse.lane.report PATH --json
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, args} = OptionParser.parse!(argv, strict: [json: :boolean])

    path =
      case args do
        [] -> Gatehouse.Config.root()
        [path] -> Path.expand(path)
        _ -> Mix.raise("usage: mix gatehouse.lane.report [PATH] [--json]")
      end

    case Gatehouse.OpenSpec.Lane.report(path) do
      {:ok, report} ->
        Mix.shell().info(
          if opts[:json], do: JSON.encode!(report), else: Gatehouse.LaneReport.describe(report)
        )

      {:error, message} ->
        Mix.raise("gatehouse.lane.report: " <> message)
    end
  end
end
