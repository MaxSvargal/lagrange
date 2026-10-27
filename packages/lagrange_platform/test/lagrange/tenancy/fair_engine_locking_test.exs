defmodule Lagrange.Tenancy.FairEngineLockingTest do
  @moduledoc """
  The `FOR UPDATE … SKIP LOCKED` half of `Lagrange.Tenancy.FairEngine`.

  ## Why this is a separate file with `:real_schemas`

  ⚠️ Row-lock contention **cannot be observed inside the SQL sandbox**. Every
  connection there shares one enclosing transaction, so two "producers" never
  actually contend for a lock -- a test written in `fair_engine_test.exs` would
  pass whether or not `SKIP LOCKED` was present. MEASURED: dropping
  `skip locked` from the engine left all 14 tests in that file green.

  This file therefore opts out via `:real_schemas`, which
  `Lagrange.Platform.DataCase` maps to `Ecto.Adapters.SQL.Sandbox.mode(:auto)`
  -- statements commit, and separate connections are genuinely separate.

  ## Why the lock matters more here than for the stock engine

  `Oban.Engines.Basic` claims jobs with a single `UPDATE … FROM (subset)`, so
  selection and claim are one statement. `FairEngine` cannot: Postgres refuses
  `FOR UPDATE is not allowed with window functions`, so the rank is computed in
  a CTE and the claim is a second statement in the same transaction.

  That split is safe **only** because the rows are locked from the moment they
  are selected until the transaction commits. Without the lock, two producers
  can select the same rows and both mark them executing -- running a tenant's
  job twice.
  """
  # Sync: shared_sandbox -- the sweep truncates every public table
  use Lagrange.Platform.DataCase, async: false
  # guards: unstated -- concurrent producers skip held rows and never hand out one job twice

  defp conf, do: Oban.Config.new(repo: Repo, engine: Lagrange.Tenancy.FairEngine)

  @moduletag :real_schemas

  setup do
    queue = "lock_#{System.unique_integer([:positive])}"
    on_exit(fn -> Repo.query!("delete from oban_jobs where queue = $1", [queue]) end)
    %{queue: queue, tenant: "t-#{System.unique_integer([:positive])}"}
  end

  defp insert(queue, tenant, count) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    rows =
      for _ <- 1..count do
        %{
          state: "available",
          queue: queue,
          worker: "Probe",
          args: %{"tenant_id" => tenant},
          priority: 0,
          inserted_at: now,
          scheduled_at: now,
          attempted_by: nil,
          errors: [],
          tags: [],
          meta: %{}
        }
      end

    Repo.insert_all("oban_jobs", rows)
  end

  defp meta(queue, node) do
    %{queue: queue, limit: 10, paused: false, node: node, uuid: Ecto.UUID.generate()}
  end

  @tag subject: "Lagrange.Tenancy.FairEngine/producer-skips-rows-another-producer-holds-rather"
  test "🔒 a producer skips rows another producer holds, rather than blocking", ctx do
    insert(ctx.queue, ctx.tenant, 5)

    parent = self()

    # Hold an exclusive lock on every row in a committed, separate transaction.
    holder =
      Task.async(fn ->
        Repo.transaction(fn ->
          Repo.query!("select id from oban_jobs where queue = $1 for update", [ctx.queue])
          send(parent, :locked)

          receive do
            :release -> :ok
          after
            10_000 -> :timeout
          end
        end)
      end)

    assert_receive :locked, 5_000

    # The engine must come back empty-handed and NOT hang. A five-second budget
    # is far past any healthy fetch; without `SKIP LOCKED` this blocks until the
    # holder releases, which is the failure being guarded.
    fetcher =
      Task.async(fn ->
        Oban.Engine.fetch_jobs(conf(), meta(ctx.queue, "contender"), %{})
      end)

    assert {:ok, {_meta, []}} = Task.await(fetcher, 5_000),
           "the engine claimed rows another transaction holds locked, or blocked " <>
             "waiting for them -- `SKIP LOCKED` is what lets a second producer " <>
             "make progress instead of stalling the queue"

    send(holder.pid, :release)
    Task.await(holder, 10_000)
  end

  @tag subject: "Lagrange.Tenancy.FairEngine/sequential-second-fetch-claims-nothing"
  test "a sequential second fetch claims nothing", ctx do
    # ⚠️ This is NOT the double-claim guard, and is kept only to say so. An
    # earlier draft asserted it as if it were, on the theory that a committed
    # claim would still appear available to the CTE's snapshot. MEASURED, and
    # the theory is wrong: a second fetch runs in its own transaction with a
    # fresh snapshot that already sees the commit, so it correctly claims
    # nothing **even with the state re-check removed**.
    #
    # The real hazard needs two transactions whose snapshots OVERLAP, which only
    # concurrency produces -- see the racing test below, which is what actually
    # found the defect.
    insert(ctx.queue, ctx.tenant, 1)

    {:ok, {_meta, [first]}} =
      Oban.Engine.fetch_jobs(conf(), meta(ctx.queue, "producer-a"), %{})

    assert first.state == "executing"

    {:ok, {_meta, second}} =
      Oban.Engine.fetch_jobs(conf(), meta(ctx.queue, "producer-b"), %{})

    assert second == []
  end

  @tag subject: "Lagrange.Tenancy.FairEngine/concurrent-producers-never-hand-same-job-out"
  test "🔒 concurrent producers never hand the same job out twice", ctx do
    # The test that found the defect: without a `state` re-check on the locking
    # select, two producers whose transaction snapshots overlap can both pass
    # the same row -- one locks it after the other has claimed but while its own
    # snapshot still shows it available.
    #
    # ⚠️ **This test is probabilistic, and that limit is stated rather than
    # hidden.**
    #
    # Making it dependable would need several hundred rounds, which is too slow
    # to sit in the suite. What is kept instead is a test that catches the defect
    # about half the time it is present and never fails when it is absent (8/8
    # seeds green against correct code), plus this note so a future reader does
    # not mistake a green run for proof.
    #
    # ⚠️ Do not "fix" the flakiness by loosening the assertion. A single
    # duplicate here means a tenant's job ran twice.
    producers = 8

    for round <- 1..40 do
      queue = "#{ctx.queue}-r#{round}"
      insert(queue, ctx.tenant, producers)

      parent = self()

      tasks =
        for n <- 1..producers do
          Task.async(fn ->
            send(parent, {:ready, self()})

            receive do
              :go -> :ok
            after
              10_000 -> :timeout
            end

            {:ok, {_meta, jobs}} =
              Oban.Engine.fetch_jobs(conf(), meta(queue, "n-#{n}"), %{})

            Enum.map(jobs, & &1.id)
          end)
        end

      for _ <- 1..producers do
        assert_receive {:ready, pid}, 10_000
        Process.put({:pid, pid}, true)
      end

      for task <- tasks, do: send(task.pid, :go)

      claimed = tasks |> Task.await_many(15_000) |> List.flatten()

      Repo.query!("delete from oban_jobs where queue = $1", [queue])

      assert length(claimed) == length(Enum.uniq(claimed)),
             "round #{round}: #{length(claimed) - length(Enum.uniq(claimed))} job(s) " <>
               "were handed to more than one producer -- this engine's select and " <>
               "claim are two statements, so a row can be locked after another " <>
               "producer has already claimed it"

      assert length(claimed) == producers,
             "round #{round}: producers claimed #{length(claimed)} of #{producers} " <>
               "jobs -- rows were stranded rather than picked up"
    end
  end

  @tag subject: "Lagrange.Tenancy.FairEngine/concurrent-producers-together-claim-each-job-exactly"
  test "concurrent producers together claim each job exactly once", ctx do
    insert(ctx.queue, ctx.tenant, 40)

    claimed =
      1..8
      |> Task.async_stream(
        fn n ->
          {:ok, {_meta, jobs}} =
            Oban.Engine.fetch_jobs(conf(), meta(ctx.queue, "n-#{n}"), %{})

          Enum.map(jobs, & &1.id)
        end,
        max_concurrency: 8,
        timeout: 10_000
      )
      |> Enum.flat_map(fn {:ok, ids} -> ids end)

    assert length(claimed) == length(Enum.uniq(claimed)),
           "a job was handed to more than one producer"

    assert length(claimed) == 40,
           "producers claimed #{length(claimed)} of 40 available jobs -- rows " <>
             "were skipped and left stranded rather than picked up"
  end
end
