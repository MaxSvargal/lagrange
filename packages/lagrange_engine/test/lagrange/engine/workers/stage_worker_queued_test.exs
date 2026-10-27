defmodule Lagrange.Engine.Workers.StageWorkerQueuedTest do
  @moduledoc """
  `engine/FR-427`: `StageWorker.queued?/2` finds a waiting start job under its
  own name.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Workers.StageWorker
  alias Lagrange.Platform.TestRepo, as: Repo

  @tag subject: "Lagrange.Engine.Workers.StageWorker/waiting-job-named-stage-worker-counts"
  test "a waiting job counts" do
    run_id = Ecto.UUID.generate()
    job!("Lagrange.Engine.Workers.StageWorker", run_id, "available")

    assert StageWorker.queued?(run_id, :planner)
    refute StageWorker.queued?(run_id, :coder)
  end

  @tag subject: "Lagrange.Engine.Workers.StageWorker/executing-finished-job-does-not"
  test "an executing or finished job does not count" do
    run_id = Ecto.UUID.generate()
    job!("Lagrange.Engine.Workers.StageWorker", run_id, "executing")
    job!("Lagrange.Engine.Workers.StageWorker", run_id, "completed")

    refute StageWorker.queued?(run_id, :planner)
  end

  @tag subject: "Lagrange.Engine.Workers.StageWorker/another-worker-s-job-same"
  test "another worker's job for the same run does not count" do
    run_id = Ecto.UUID.generate()
    job!("Lagrange.Engine.Workers.SettleStageWorker", run_id, "available")

    refute StageWorker.queued?(run_id, :planner)
  end

  defp job!(worker, run_id, state) do
    %{"run_id" => run_id, "role" => "planner"}
    |> Oban.Job.new(worker: worker, queue: "stages")
    |> Ecto.Changeset.put_change(:state, state)
    |> Repo.insert!()
  end
end
