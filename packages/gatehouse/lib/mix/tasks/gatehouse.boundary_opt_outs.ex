defmodule Mix.Tasks.Gatehouse.BoundaryOptOuts do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Counts boundary opt-outs against their baseline"

  @moduledoc """
  Count the modules that opt out of the boundary checker and check the count
  against its baseline (`verification/FR-057`). From the repository root:

      mix gatehouse.boundary_opt_outs
      mix gatehouse.boundary_opt_outs --write

  With no flag it lists each opt-out and reports (exit 0) when an app counts
  more than its row in the `boundary:` baseline, naming the
  opt-outs `HEAD` does not hold. `--write` lowers rows and never raises one;
  a raise is a hand edit.
  """
  use Mix.Task

  alias Gatehouse.BoundaryOptOuts

  @requirements ["app.config"]

  @impl Mix.Task
  def run(argv) do
    root = Gatehouse.Config.root()
    relative = BoundaryOptOuts.baseline_path(root)
    path = Path.join(root, relative)
    opt_outs = BoundaryOptOuts.measure(root)
    counts = BoundaryOptOuts.counts(root, opt_outs)

    baseline =
      case File.read(path) do
        {:ok, text} -> BoundaryOptOuts.read(text)
        {:error, _} -> %{}
      end

    for {_app, module, file} <- opt_outs, do: IO.puts("#{file}  #{module}")

    if "--write" in argv do
      File.write!(path, BoundaryOptOuts.render(BoundaryOptOuts.lowered(baseline, counts)))
      IO.puts("wrote #{relative}, lowered")
    else
      previous = BoundaryOptOuts.measure_at(root, "HEAD")

      case BoundaryOptOuts.verdict(baseline, opt_outs, previous, counts, relative) do
        {:ok, report} -> IO.puts(report)
        {:error, report} -> IO.puts("reported: " <> report)
      end
    end
  end
end
