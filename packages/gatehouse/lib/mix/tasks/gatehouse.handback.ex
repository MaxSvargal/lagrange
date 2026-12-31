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

  The throwaway worktree gets clones of the lane's `deps` and of the
  `node_modules` beside each tracked `package.json` (`testing/FR-1295`). A
  lane that tracks `assets/package.json` with no `assets/node_modules` is
  refused before the merge: `mix gatehouse.lane.new` installs it.

      mix gatehouse.handback
      mix gatehouse.handback --base develop
      mix gatehouse.handback --cheap   # a lane's own: the static steps and `handback: [cheap: [STEP]]`, no suite
      mix gatehouse.handback --quick   # `Gatehouse.Handback.Quick`: the static steps over the lane's changed files, in its own tree
      mix gatehouse.handback --quick --tests   # and the test files the tasks it ticked name
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv), do: Gatehouse.Handback.main(argv)
end
