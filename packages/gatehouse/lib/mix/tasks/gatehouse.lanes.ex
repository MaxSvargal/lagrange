defmodule Mix.Tasks.Gatehouse.Lanes do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs the test lanes side by side"
  @moduledoc """
  Runs every lane of the `tests: [lanes:]` table side by side, partitioned.

      mix gatehouse.lanes              # every lane
      mix gatehouse.lanes --full       # records passes; a closure miss fails the run
      mix gatehouse.lanes --set NAME   # the table's named lanes
      mix gatehouse.lanes --dry-run    # prints the lanes and their env

  Other arguments replace every lane's `mix test` arguments.
  """
  use Mix.Task

  @impl Mix.Task
  def run(args) do
    Mix.Task.run("compile")
    Gatehouse.Tests.Lanes.main(args)
  end
end
