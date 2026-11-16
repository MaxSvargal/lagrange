defmodule Mix.Tasks.Gatehouse.Lane.Done do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Removes a landed lane's worktree and branch"
  @moduledoc """
  Removes the worktree `mix gatehouse.lane.new NAME` made, or the one at
  PATH, and its branch (`lane/NAME`, the one checked out at PATH, or the one
  `--branch` names), only when the branch is an ancestor of the local
  `origin/main` (`coding-loop/FR-257`). An unmerged branch is refused with
  its commits named, a worktree with uncommitted files is kept with each
  path named, and nothing is removed; both exit 1. `git worktree remove`
  never gets `--force`. A lane with neither a worktree nor a branch exits
  0, printing that it is already removed.

      mix gatehouse.lane.done NAME [--branch BRANCH]
      mix gatehouse.lane.done PATH [--branch BRANCH]
  """
  use Mix.Task

  @usage "usage: mix gatehouse.lane.done NAME|PATH [--branch BRANCH]"

  @impl Mix.Task
  def run(argv) do
    {opts, args, _} = OptionParser.parse(argv, strict: [branch: :string])

    target =
      case args do
        [target] -> target
        _ -> Mix.raise(@usage)
      end

    case Gatehouse.OpenSpec.LaneDone.done(Gatehouse.Config.root(), target, opts) do
      {:ok, line} -> Mix.shell().info(line)
      {:error, message} -> Mix.raise("gatehouse.lane.done: " <> message)
    end
  end
end
