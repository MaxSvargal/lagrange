defmodule Mix.Tasks.Gatehouse.Flake.Rate do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints the flaky tests from flake events and run counts"
  @moduledoc """
  Prints each flaky test: its key, name, flake events in the window and
  its rate over the runs the recorder counted (`tests: [flake:]`).

      mix gatehouse.flake.rate
      mix gatehouse.flake.rate --days 14
  """
  use Mix.Task

  @impl Mix.Task
  def run(args), do: Gatehouse.Tests.FlakeRate.main(Gatehouse.Config.root(), args)
end
