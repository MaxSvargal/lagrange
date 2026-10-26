defmodule Mix.Tasks.Gatehouse.Fix do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs the fixes of the precommit steps that failed"
  @moduledoc """
  Runs `precommit`'s steps scoped by the diff, then the gate module's own
  repairs and the `{:run, command}` fix of every step that failed.

      mix gatehouse.fix
      mix gatehouse.fix --dry-run   # prints the fixes instead
  """
  use Mix.Task

  @impl Mix.Task
  def run(args), do: Gatehouse.Gates.fix(args)
end
