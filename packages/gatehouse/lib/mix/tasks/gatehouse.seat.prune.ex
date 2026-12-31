defmodule Mix.Tasks.Gatehouse.Seat.Prune do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs the lane prune in every repository registered on this seat"
  @moduledoc """
  Removes the aborted-fetch files older than `GATEHOUSE_SEAT_GARBAGE_HOURS`
  (6) and runs `git gc --auto` in each repository of
  `~/.config/lagrange/seat-repos` (`testing/FR-2074`), then `mix
  gatehouse.lanes.prune` in each that has linked worktrees
  (`testing/FR-1342`), logging one block per repository as it ends. A path
  that is no longer a repository is skipped and a failing repository does not
  stop the next. The repositories share
  `GATEHOUSE_PRUNE_BUDGET_SECONDS` (2700); what one does not finish it does on
  a later day (`testing/FR-12283`). Exits 0. The agent that
  `mix gatehouse.seat.install` writes runs this daily.

      mix gatehouse.seat.prune
  """
  use Mix.Task

  @impl Mix.Task
  def run(_argv), do: Gatehouse.Seat.Prune.prune_all(fn line -> Mix.shell().info(line) end)
end
