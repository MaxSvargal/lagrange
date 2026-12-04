defmodule Mix.Tasks.Gatehouse.Land do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Queues a lane's branch for landing, runs the one lander, or shows the queue"
  @moduledoc """
  One landing queue per repository and one lander at a time
  (`coding-loop/FR-155`), as `Gatehouse.OpenSpec.Land` implements them.

      mix gatehouse.land enqueue [BRANCH] [--change CHANGE] [--lane PATH]
      mix gatehouse.land enqueue --from-handback PATH
      mix gatehouse.land run
      mix gatehouse.land status

  `enqueue` adds the branch (default the one checked out here) to the queue
  under the repository's common git directory, or updates its head in its
  place. With `--from-handback PATH` it queues the lane a hand-back record
  names, with the record's queue options, after checking its landing status
  and that the remote holds its tip (`coding-loop/FR-955`). `run` lands
  the queue first in, first out, or, when a live lander holds the lock,
  prints its pid and the queue's length and exits 0 at once. `status` prints
  the lander, the queue in order and the last ten outcomes.
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    case Gatehouse.OpenSpec.Land.command(Gatehouse.Config.root(), argv, []) do
      {0, text} ->
        Mix.shell().info(text)

      {status, text} ->
        Mix.shell().error(text)
        exit({:shutdown, status})
    end
  end
end
