defmodule Axonn.Engine.Workers.StageWorkerQueuedTest do
  @moduledoc """
  `agents/FR-427`: `StageWorker.queued?/2` finds a waiting start job under its
  own name and under the name an old node stores during a rolling restart.
  """
  use Axonn.Engine.Test.DataCase, async: true

  alias Axonn.Engine.Workers.StageWorker
  alias Axonn.Platform.TestRepo, as: Repo

  for worker <- ["Axonn.Engine.Workers.StageWorker", "Axonn.Agents.Workers.RunStageWorker"] do
    @tag subject: "Axonn.Engine.Workers.StageWorker/waiting-job-named-#{worker}-counts"
    test "a waiting job named #{worker} counts" do
      run_id = Ecto.UUID.generate()
      job!(unquote(worker), run_id, "available")

      assert StageWorker.queued?(run_id, :planner)
      refute StageWorker.queued?(run_id, :coder)
    end
  end

  @tag subject: "Axonn.Engine.Workers.StageWorker/executing-finished-job-does-not"
  test "an executing or finished job does not count" do
    run_id = Ecto.UUID.generate()
    job!("Axonn.Agents.Workers.RunStageWorker", run_id, "executing")
    job!("Axonn.Engine.Workers.StageWorker", run_id, "completed")

    refute StageWorker.queued?(run_id, :planner)
  end

  @tag subject: "Axonn.Engine.Workers.StageWorker/another-worker-s-job-same"
  test "another worker's job for the same run does not count" do
    run_id = Ecto.UUID.generate()
    job!("Axonn.Engine.Workers.SettleStageWorker", run_id, "available")

    refute StageWorker.queued?(run_id, :planner)
  end

  defp job!(worker, run_id, state) do
    %{"run_id" => run_id, "role" => "planner"}
    |> Oban.Job.new(worker: worker, queue: "stages")
    |> Ecto.Changeset.put_change(:state, state)
    |> Repo.insert!()
  end
end
