defmodule Mix.Tasks.Gatehouse.Handback do
  use Boundary, classify_to: Gatehouse

  @shortdoc "Ends a lane: refuses uncommitted work, trial-merges the base and runs the whole-tree checks"
  @moduledoc """
  Ends a lane (`testing/FR-1034`) through `Gatehouse.Handback`: refuses
  uncommitted or untracked work, merges the base into a throwaway worktree
  of the lane's head, renumbers the lane's draft ids the base took, runs the
  whole-tree checks there and records the verdict under the merged tree's
  hash in `Gatehouse.Verdicts`. On every exit it writes the lane's report
  (`Gatehouse.LaneReport`, `coding-loop/FR-153`) with its own verdict.

      mix gatehouse.handback
      mix gatehouse.handback --base develop
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv), do: Gatehouse.Handback.main(argv)
end
