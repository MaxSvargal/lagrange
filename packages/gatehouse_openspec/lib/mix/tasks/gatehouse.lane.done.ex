defmodule Mix.Tasks.Gatehouse.Lane.Done do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Removes a landed lane's worktree and branch"
  @moduledoc """
  Removes the worktree `mix gatehouse.lane.new NAME` made and its branch
  `lane/NAME` (`--branch` names another), only when the branch is an
  ancestor of the local `origin/main` (`coding-loop/FR-257`). An unmerged
  branch is refused with its commits named, and nothing is removed.

      mix gatehouse.lane.done NAME [--branch BRANCH]
  """
  use Mix.Task

  @usage "usage: mix gatehouse.lane.done NAME [--branch BRANCH]"

  @impl Mix.Task
  def run(argv) do
    {opts, args, _} = OptionParser.parse(argv, strict: [branch: :string])

    name =
      case args do
        [name] -> name
        _ -> Mix.raise(@usage)
      end

    case Gatehouse.OpenSpec.LaneDone.remove(Gatehouse.Config.root(), name, opts) do
      {:ok, path} -> Mix.shell().info("removed " <> path)
      {:error, message} -> Mix.raise("gatehouse.lane.done: " <> message)
    end
  end
end
