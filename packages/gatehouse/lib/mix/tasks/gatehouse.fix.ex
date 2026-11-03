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
  def run(args) do
    case Gatehouse.Gates.fix_env(Mix.Project.get(), Mix.env()) do
      nil ->
        Gatehouse.Gates.fix(args)

      env ->
        command = Enum.join(["mix gatehouse.fix" | args], " ")
        status = Mix.shell().cmd(command, env: [{"MIX_ENV", to_string(env)}])
        if status != 0, do: exit({:shutdown, status})
    end
  end
end
