defmodule Axonn.Promoted.RunTheEngineWithoutTheBuilder.StepQueueTest do
  @moduledoc """
  Promoted out of the archived change run-the-engine-without-the-builder.

  `agents/FR-494` -- a step that names a job queue runs there, and the rest
  on the stage queue.
  """
  # Sync: node_global -- drives the shared stages queue.
  use Axonn.Engine.Test.DataCase, async: false

  import Ecto.Query

  @moduletag given: [:tenant, scope: :platform_admin]

  @tag scenario: "agents/FR-494/S1"
  test "a step that names a queue runs there", %{scope: scope} do
    report = Axonn.Engine.Test.run(Axonn.Engine.Test.Flows.Queued, %{}, scope: scope)
    run_id = report.run.id

    assert report.run.state == :completed

    jobs =
      Oban.Repo.all(
        Oban.config(),
        from(j in Oban.Job,
          where: fragment("?->>'run_id' = ?", j.args, ^run_id),
          select: {fragment("?->>'role'", j.args), j.queue, j.state}
        )
      )

    assert Enum.sort(jobs) == [
             {"command", "commands", "completed"},
             {"prepare", "stages", "completed"}
           ]
  end
end
