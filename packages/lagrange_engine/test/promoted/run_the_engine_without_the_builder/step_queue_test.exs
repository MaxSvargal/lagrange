defmodule Lagrange.Promoted.RunTheEngineWithoutTheBuilder.StepQueueTest do
  @moduledoc """
  Promoted out of the archived change run-the-engine-without-the-builder.

  `agents/FR-494` -- a step that names a job queue runs there, and the rest
  on the stage queue.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  import Ecto.Query

  @moduletag given: [:tenant, scope: :platform_admin]

  @tag subject: "Lagrange.Engine.Flow/step-names-queue-runs-there"
  test "a step that names a queue runs there", %{scope: scope} do
    report = Lagrange.Engine.Test.run(Lagrange.Engine.Test.Flows.Queued, %{}, scope: scope)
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
