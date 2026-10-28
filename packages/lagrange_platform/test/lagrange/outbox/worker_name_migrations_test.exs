defmodule Lagrange.Outbox.WorkerNameMigrationsTest do
  @moduledoc """
  `platform/FR-021` -- the migration templates a product ships to move the
  stored jobs of `Lagrange.Effects.Workers.RunEffect` to
  `Lagrange.Outbox.Workers.RunEffect`: the expansion with the pin that
  renames it, the contraction one release later.

  Driven through `Ecto.Migrator` inside the sandbox, so the version rows it
  writes are rolled back with everything else.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Platform.TestRepo

  @templates Path.expand("../../../priv/templates/migrations", __DIR__)
  @expansion MyApp.Repo.Migrations.MoveJobsToTheOutboxWorker
  @contraction MyApp.Repo.Migrations.MoveTheOldSlotJobsToTheOutboxWorker
  @old "Lagrange.Effects.Workers.RunEffect"
  @new "Lagrange.Outbox.Workers.RunEffect"

  unless Code.ensure_loaded?(@expansion),
    do: Code.require_file("move_jobs_to_the_outbox_worker.exs", @templates)

  unless Code.ensure_loaded?(@contraction),
    do: Code.require_file("move_the_old_slot_jobs_to_the_outbox_worker.exs", @templates)

  @tag subject: "platform/FR-021/the-expansion-moves-waiting-jobs-and-back"
  test "the expansion moves a waiting job, keeps a finished one, reruns as a no-op and moves it back on down" do
    waiting = insert_job(@old, "available")
    finished = insert_job(@old, "completed")

    migrate!(1, @expansion, :up)
    assert {worker(waiting), worker(finished)} == {@new, @old}

    migrate!(2, @expansion, :up)
    assert {worker(waiting), worker(finished)} == {@new, @old}

    migrate!(1, @expansion, :down)
    assert {worker(waiting), worker(finished)} == {@old, @old}
  end

  @tag subject: "platform/FR-021/the-contraction-moves-jobs-an-old-node"
  test "the contraction moves a job an old node stored after the expansion ran" do
    migrate!(11, @expansion, :up)
    stray = insert_job(@old, "scheduled")

    migrate!(12, @contraction, :up)

    assert worker(stray) == @new
  end

  defp insert_job(worker, state) do
    %{rows: [[id]]} =
      TestRepo.query!(
        "INSERT INTO oban_jobs (state, queue, worker, args) VALUES ($1, 'effects', $2, '{}') RETURNING id",
        [state, worker]
      )

    id
  end

  defp worker(id) do
    %{rows: [[worker]]} = TestRepo.query!("SELECT worker FROM oban_jobs WHERE id = $1", [id])
    worker
  end

  defp migrate!(version, migration, direction) do
    assert [version] ==
             Ecto.Migrator.run(TestRepo, [{version, migration}], direction,
               all: true,
               log: false,
               migration_lock: false
             )
  end
end
