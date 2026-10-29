defmodule Lagrange.Hosting.NameMigrationsTest do
  @moduledoc """
  `platform/FR-034` -- the templates a product ships to rename the hosting
  module names stored in jobs and outbox runs: the expansion with the pin
  that moves the modules, the contraction one release later.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Platform.TestRepo

  @templates Path.expand("../../../priv/templates/migrations", __DIR__)
  @expansion MyApp.Repo.Migrations.MoveHostingNames
  @contraction MyApp.Repo.Migrations.MoveTheOldNodeHostingNames

  unless Code.ensure_loaded?(@expansion),
    do: Code.require_file("move_hosting_names.exs", @templates)

  unless Code.ensure_loaded?(@contraction),
    do: Code.require_file("move_the_old_node_hosting_names.exs", @templates)

  test "the expansion renames a job and an outbox run, and a second run changes nothing" do
    job = insert_job("Axonn.Hosting.Workers.ColdStartWorker")
    routing = insert_job("Axonn.Routing.Workers.Verify")
    other = insert_job("Lagrange.Engine.Workers.RunReconcileWorker")

    run =
      insert_run(
        "Axonn.Hosting.ApplicationSecret",
        "Axonn.Hosting.ApplicationSecret.Effects.RefreshWorkspaces"
      )

    migrate!(1, @expansion, :up)

    assert worker(job) == "Lagrange.Hosting.Workers.ColdStartWorker"
    assert worker(routing) == "Lagrange.Hosting.Routing.Workers.Verify"
    assert worker(other) == "Lagrange.Engine.Workers.RunReconcileWorker"

    assert names(run) ==
             [
               "Lagrange.Hosting.ApplicationSecret",
               "Lagrange.Hosting.ApplicationSecret.Effects.RefreshWorkspaces"
             ]

    migrate!(2, @expansion, :up)
    assert worker(job) == "Lagrange.Hosting.Workers.ColdStartWorker"
    assert worker(routing) == "Lagrange.Hosting.Routing.Workers.Verify"

    migrate!(1, @expansion, :down)
    assert worker(job) == "Axonn.Hosting.Workers.ColdStartWorker"
    assert worker(routing) == "Axonn.Routing.Workers.Verify"
  end

  test "the expansion points the scrape pass index at the renamed worker, and reruns harmlessly" do
    migrate!(21, @expansion, :up)
    assert scrape_index() =~ "'Lagrange.Hosting.Workers.RequestActivityScrapeWorker'"

    migrate!(22, @expansion, :up)
    assert scrape_index() =~ "'Lagrange.Hosting.Workers.RequestActivityScrapeWorker'"

    migrate!(21, @expansion, :down)
    assert scrape_index() =~ "'Axonn.Hosting.Workers.RequestActivityScrapeWorker'"
  end

  test "the contraction renames what an old node wrote after the expansion, and reruns as a no-op" do
    migrate!(11, @expansion, :up)
    renamed = insert_job("Lagrange.Hosting.Reconcile")
    stray = insert_job("Axonn.Hosting.Workers.ReleaseSweep")
    run = insert_run("Axonn.Routing.DomainRegistration", "Axonn.Routing.Effects.Attach")

    migrate!(12, @contraction, :up)
    migrate!(13, @contraction, :up)

    assert worker(stray) == "Lagrange.Hosting.Workers.ReleaseSweep"
    assert worker(renamed) == "Lagrange.Hosting.Reconcile"

    assert names(run) == [
             "Lagrange.Hosting.Routing.DomainRegistration",
             "Lagrange.Hosting.Routing.Effects.Attach"
           ]
  end

  defp insert_job(worker) do
    %{rows: [[id]]} =
      TestRepo.query!(
        "INSERT INTO oban_jobs (state, queue, worker, args) VALUES ('available', 'deployment', $1, '{}') RETURNING id",
        [worker]
      )

    id
  end

  defp insert_run(resource, effect) do
    %{rows: [[id]]} =
      TestRepo.query!(
        "INSERT INTO effect_runs (effect, key, resource) VALUES ($1, $2, $3) RETURNING id",
        [effect, Ecto.UUID.generate(), resource]
      )

    id
  end

  defp worker(id) do
    %{rows: [[worker]]} = TestRepo.query!("SELECT worker FROM oban_jobs WHERE id = $1", [id])
    worker
  end

  defp names(id) do
    %{rows: [names]} =
      TestRepo.query!("SELECT resource, effect FROM effect_runs WHERE id = $1", [id])

    names
  end

  defp scrape_index do
    %{rows: [[definition]]} =
      TestRepo.query!(
        "SELECT indexdef FROM pg_indexes WHERE indexname = 'oban_jobs_request_activity_scrape_completed'"
      )

    definition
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
