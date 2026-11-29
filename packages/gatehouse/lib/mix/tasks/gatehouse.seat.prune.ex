defmodule Mix.Tasks.Gatehouse.Seat.Prune do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs the lane prune in every repository registered on this seat"
  @moduledoc """
  Runs `mix gatehouse.lanes.prune` in each repository of
  `~/.config/lagrange/seat-repos` (`testing/FR-1342`), logging one block per
  repository. A path that is no longer a repository is skipped and a failing
  repository does not stop the next. Exits 0. The agent that
  `mix gatehouse.seat.install` writes runs this daily.

      mix gatehouse.seat.prune
  """
  use Mix.Task

  @impl Mix.Task
  def run(_argv), do: Gatehouse.Seat.Prune.prune_all(fn line -> Mix.shell().info(line) end)
end
