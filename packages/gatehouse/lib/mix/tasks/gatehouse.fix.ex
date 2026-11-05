defmodule Mix.Tasks.Gatehouse.Fix do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs the fixes of the precommit steps that failed"
  @moduledoc """
  Runs `precommit`'s steps scoped by the diff, then the gate module's own
  repairs and the `{:run, command}` fix of every step that failed.

      mix gatehouse.fix
      mix gatehouse.fix --dry-run   # prints the fixes instead

  It runs in the environment the project's `cli/0` prefers for `precommit`,
  and so do the fixes it runs.
  """
  use Mix.Task

  @impl Mix.Task
  def run(args),
    do: Gatehouse.Gates.in_gate_env("gatehouse.fix", args, fn -> Gatehouse.Gates.fix(args) end)
end
