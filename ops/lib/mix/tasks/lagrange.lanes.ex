defmodule Mix.Tasks.Lagrange.Lanes do
  @shortdoc "Prints one table of the local lane worktrees"
  @moduledoc """
  Prints the lane worktrees beside the main checkout through
  `Ops.LaneTable` (`coding-loop/FR-258`): branch, commits ahead of the
  local `origin/main`, merged or not, age of the last commit, uncommitted
  files and the OpenSpec changes each touches with their status. It reads
  only and fetches nothing.

      mix lagrange.lanes
  """

  use Mix.Task

  @impl Mix.Task
  def run(_argv) do
    Ops.Gates.root() |> Ops.LaneTable.rows() |> Ops.LaneTable.format() |> Mix.shell().info()
  end
end
