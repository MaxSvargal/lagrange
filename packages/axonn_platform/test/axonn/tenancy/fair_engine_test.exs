defmodule Axonn.Tenancy.FairEngineTest do
  @moduledoc """
  One tenant's consumption must not deny another tenant's ability to
  start or continue runs.

  ## What this file does NOT restate

  `FR-006` is a **fairness** property, not an isolation one, and T058's own
  wording conflated the two ("tenant A's credential must be unreachable from
  tenant B's run" -- that is `FR-005`'s reachability half, already covered by
  `credential_test.exs`'s `🔒 a tenant reaches its own credential and no other`
  block and by `funding_source_test.exs`'s cross-tenant funding test). Nothing
  in this umbrella tested the fairness property before this file.

  ## It drives the REAL engine

  ⚠️ Every assertion below goes through `Oban.Engine.fetch_jobs/3` against the
  configured engine, not through a query this file reproduces. An earlier draft
  did reproduce the ordering, and it would have passed while the engine was
  **broken**: the first working implementation raised
  `FOR UPDATE is not allowed with window functions` at runtime, which no
  reproduced query could see because the reproduction had no `FOR UPDATE`.
  """
  use Axonn.Platform.DataCase, async: true
  # guards: unstated -- one tenant's backlog never denies another tenant a queue slot

  defp conf, do: Oban.Config.new(repo: Repo, engine: Axonn.Tenancy.FairEngine)

  @demand 10

  defp insert(queue, tenant_id, count, opts \\ []) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    priority = Keyword.get(opts, :priority, 0)
    key = Keyword.get(opts, :key, "tenant_id")
    args = if tenant_id, do: %{key => tenant_id}, else: %{}

    rows =
      for _ <- 1..count do
        %{
          state: "available",
          queue: queue,
          worker: "Probe",
          args: args,
          priority: priority,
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

  # The real thing. `meta` is the shape a producer holds
  # (`oban/queues/producer.ex`), and `running` is empty because nothing is.
  defp fetch(queue, demand \\ @demand) do
    meta = %{
      queue: queue,
      limit: demand,
      paused: false,
      node: "fairness-test",
      uuid: Ecto.UUID.generate()
    }

    {:ok, {_meta, jobs}} = Oban.Engine.fetch_jobs(conf(), meta, %{})
    Enum.map(jobs, &(&1.args["tenant_id"] || &1.args["tenant"] || &1.args["capture_id"]))
  end

  setup do
    %{
      queue: "fair_#{System.unique_integer([:positive])}",
      loud: "loud-#{System.unique_integer([:positive])}",
      quiet: "quiet-#{System.unique_integer([:positive])}",
      mid: "mid-#{System.unique_integer([:positive])}"
    }
  end

  describe "🔒 the starvation FR-006 forbids is real (T058)" do
    @tag subject: "Axonn.Tenancy.FairEngine/fifo-ordering-hands-tenant-every-slot"
    test "FIFO ordering hands one tenant every slot", ctx do
      # The defect, demonstrated against the ordering the stock engine uses, so
      # the tests below cannot pass merely because starvation was impossible
      # here for environmental reasons.
      insert(ctx.queue, ctx.loud, 20)
      insert(ctx.queue, ctx.quiet, 1)

      fifo =
        from(j in "oban_jobs",
          where: j.state == "available" and j.queue == ^ctx.queue,
          order_by: [asc: j.priority, asc: j.scheduled_at, asc: j.id],
          limit: @demand,
          select: fragment("?->>'tenant_id'", j.args)
        )
        |> Repo.all()

      assert Enum.frequencies(fifo) == %{ctx.loud => 10},
             "the stock ordering (`basic.ex:96-103`) did not starve the quiet " <>
               "tenant, so there is no defect here for the engine to fix and " <>
               "every assertion below proves nothing"

      refute ctx.quiet in fifo
    end
  end

  describe "🔒 the fair engine shares capacity across tenants (FR-006)" do
    @tag subject: "Axonn.Tenancy.FairEngine/quiet-tenant-blocked-50-job-backlog-enqueued"
    test "a quiet tenant is not blocked by a 50-job backlog enqueued first", ctx do
      # ⚠️ One batch, all at the same priority, loud first. This is the shape an
      # enqueue-time priority scheme cannot fix -- every job in a single pass
      # reads the same depth -- and it is the shape
      # `AllTenantsWorker` (`all_tenants_worker.ex:28-36`) actually produces.
      insert(ctx.queue, ctx.loud, 50)
      insert(ctx.queue, ctx.quiet, 1)
      insert(ctx.queue, ctx.mid, 3)

      tenants = fetch(ctx.queue)

      assert ctx.quiet in tenants,
             "a tenant with ONE job waited behind another tenant's 50 -- FR-006's " <>
               "prohibition exactly: one tenant's consumption denying another's " <>
               "ability to start a run"

      assert Enum.count(tenants, &(&1 == ctx.mid)) == 3,
             "the middle tenant did not get all 3 of its jobs while capacity " <>
               "remained -- fairness that only helps the quietest tenant is not " <>
               "fairness"
    end

    @tag subject: "Axonn.Tenancy.FairEngine/loud-tenant-throttled-nobody-competes"
    test "🔒 the loud tenant is NOT throttled when nobody competes", ctx do
      # ⚠️ The property is "a tenant with work waiting is not blocked", NOT "a
      # busy tenant is slowed". Slowing the only tenant working would be a
      # capacity regression sold as fairness -- and would still pass every
      # assertion above.
      insert(ctx.queue, ctx.loud, 30)

      tenants = fetch(ctx.queue)

      assert length(tenants) == @demand,
             "slots were left idle with a 30-job backlog and no competitor -- " <>
               "the engine is withholding capacity, not ordering it"

      assert Enum.frequencies(tenants) == %{ctx.loud => 10}
    end

    @tag subject: "Axonn.Tenancy.FairEngine/priority-still-selects-work-within-tenant"
    test "🔒 priority still SELECTS work within one tenant", ctx do
      # The round-robin partitions by tenant; inside a partition the original
      # priority ordering must survive, or this engine has quietly discarded
      # `priority` for every caller that relies on it.
      #
      # ⚠️ Asserted on WHICH jobs are chosen under demand pressure, not on the
      # order they come back in.
      insert(ctx.queue, ctx.loud, 5, priority: 5)
      insert(ctx.queue, ctx.loud, 5, priority: 0)

      meta = %{
        queue: ctx.queue,
        limit: 5,
        paused: false,
        node: "n",
        uuid: Ecto.UUID.generate()
      }

      {:ok, {_meta, jobs}} = Oban.Engine.fetch_jobs(conf(), meta, %{})

      assert Enum.frequencies(Enum.map(jobs, & &1.priority)) == %{0 => 5},
             "with room for only 5 of 10 jobs, the engine did not choose the " <>
               "5 at the better priority -- `priority` no longer selects work " <>
               "within a tenant"
    end

    @tag subject: "Axonn.Tenancy.FairEngine/job-tenant-id-competes-rather-than-starving"
    test "🔒 a job with no tenant_id competes rather than starving or winning", ctx do
      # `args->>'tenant_id'` is NULL for platform-level work. Postgres groups
      # NULL as its own partition, so such jobs form one pseudo-tenant. Asserted
      # because the two failure modes are opposite and both plausible: NULL
      # ranking first would let untenanted work take every slot, and NULL
      # ranking nowhere would drop it entirely.
      insert(ctx.queue, nil, 3)
      insert(ctx.queue, ctx.loud, 30)

      tenants = fetch(ctx.queue)

      assert Enum.count(tenants, &is_nil/1) == 3,
             "tenant-less jobs did not get their share -- platform work is " <>
               "either starved or given the whole queue"

      assert Enum.count(tenants, &(&1 == ctx.loud)) == 7
    end

    @tag subject: "Axonn.Tenancy.FairEngine/tenant-can-merged-platform-s-partition-name"
    test "🔒 no tenant can be merged into the platform's partition by its NAME", ctx do
      # ⚠️ Added after a plant survived. Coalescing the NULL tenant to a sentinel
      # string (`coalesce(args->>'tenant_id', 'platform')`) is the natural tidy-up
      # of the NULL partition, and it passed every other test here -- MEASURED as
      # genuinely inert for grouping, because Postgres already partitions NULL on
      # its own:
      #
      #     args->>'tenant_id'                        => [[nil, 3], ["loud", 30]]
      #     coalesce(args->>'tenant_id', 'platform')  => [["loud", 30], ["platform", 3]]
      #
      # It is NOT inert when a real tenant's ref collides with the sentinel. Same
      # probe, with a tenant literally named "platform" alongside 20 untenanted
      # jobs:
      #
      #     args->>'tenant_id'                        => [[nil, 20], ["platform", 1]]
      #     coalesce(args->>'tenant_id', 'platform')  => [["platform", 21]]
      #
      # The tenant is absorbed into the platform's partition and starved behind
      # the platform's backlog -- an FR-006 violation reachable through
      # tenant-controlled data, which is why this asserts on a name rather than
      # on the partition expression.
      insert(ctx.queue, nil, 20)
      insert(ctx.queue, "platform", 1)

      tenants = fetch(ctx.queue)

      assert "platform" in tenants,
             "a tenant was starved because its reference collided with a " <>
               "sentinel the partition expression invents -- no tenant-supplied " <>
               "value may name a partition that is not its own"
    end
  end

  describe "🔒 the engine remains an Oban engine (T058)" do
    @tag subject: "Axonn.Tenancy.FairEngine/fetched-job-marked-executing-attempt-incremented"
    test "a fetched job is marked executing, with attempt incremented", ctx do
      insert(ctx.queue, ctx.quiet, 1)

      meta = %{
        queue: ctx.queue,
        limit: @demand,
        paused: false,
        node: "n",
        uuid: Ecto.UUID.generate()
      }

      {:ok, {_meta, [job]}} = Oban.Engine.fetch_jobs(conf(), meta, %{})

      assert job.state == "executing"
      assert job.attempt == 1
      assert job.attempted_by == ["n", meta.uuid]
    end

    @tag subject: "Axonn.Tenancy.FairEngine/fetched-job-fetched-twice"
    test "🔒 a fetched job is not fetched twice", ctx do
      # The property the `FOR UPDATE SKIP LOCKED` and the transaction exist for.
      # ⚠️ This split the select and the update into two statements, which
      # `Basic` does as one -- so double-execution is a live risk here in a way
      # it is not for the stock engine.
      insert(ctx.queue, ctx.quiet, 3)

      first = fetch(ctx.queue)
      second = fetch(ctx.queue)

      assert length(first) == 3
      assert second == [], "jobs already marked executing were fetched again"
    end

    @tag subject: "Axonn.Tenancy.FairEngine/job-max-attempts-fetched"
    test "a job at max_attempts is not fetched", ctx do
      insert(ctx.queue, ctx.quiet, 1)

      Repo.update_all(
        from(j in "oban_jobs", where: j.queue == ^ctx.queue),
        set: [attempt: 20, max_attempts: 20]
      )

      assert fetch(ctx.queue) == [],
             "a job past its max_attempts was fetched -- the guard `Basic` " <>
               "applies (`j.attempt < j.max_attempts`) was lost in the rewrite"
    end

    @tag subject: "Axonn.Tenancy.FairEngine/paused-queue-fetches-nothing"
    test "a paused queue fetches nothing", ctx do
      insert(ctx.queue, ctx.quiet, 5)

      meta = %{
        queue: ctx.queue,
        limit: @demand,
        paused: true,
        node: "n",
        uuid: Ecto.UUID.generate()
      }

      assert {:ok, {_meta, []}} = Oban.Engine.fetch_jobs(conf(), meta, %{})
    end

    @tag subject: "Axonn.Tenancy.FairEngine/queue-already-limit-fetches-nothing"
    test "a queue already at its limit fetches nothing", ctx do
      insert(ctx.queue, ctx.quiet, 5)

      meta = %{
        queue: ctx.queue,
        limit: 2,
        paused: false,
        node: "n",
        uuid: Ecto.UUID.generate()
      }

      running = %{1 => :a, 2 => :b}

      assert {:ok, {_meta, []}} = Oban.Engine.fetch_jobs(conf(), meta, running)
    end

    @tag subject: "Axonn.Tenancy.FairEngine/demand-accounts-jobs-already-running"
    test "demand accounts for jobs already running", ctx do
      insert(ctx.queue, ctx.quiet, 10)

      meta = %{
        queue: ctx.queue,
        limit: 10,
        paused: false,
        node: "n",
        uuid: Ecto.UUID.generate()
      }

      {:ok, {_meta, jobs}} = Oban.Engine.fetch_jobs(conf(), meta, %{1 => :a, 2 => :b})

      assert length(jobs) == 8,
             "fetched more than the free capacity -- `limit - running` was lost"
    end

    @tag subject:
           "Axonn.Tenancy.FairEngine/insert-completion-still-work-through-delegated-callbacks"
    test "insert and completion still work through the delegated callbacks", ctx do
      assert {:ok, job} =
               Oban.insert(
                 Oban.Job.new(%{"tenant_id" => ctx.quiet}, worker: "Probe", queue: ctx.queue)
               )

      assert job.state == "available"

      # ⚠️ The job is completed as the engine itself produced it, not as a
      # hand-built `%{job | state: "executing"}`.
      meta = %{queue: ctx.queue, limit: 1, paused: false, node: "n", uuid: Ecto.UUID.generate()}
      assert {:ok, {_meta, [fetched]}} = Oban.Engine.fetch_jobs(conf(), meta, %{})
      assert fetched.id == job.id
      assert fetched.state == "executing"

      assert :ok = Oban.Engine.complete_job(conf(), fetched)
      assert Repo.get!(Oban.Job, job.id).state == "completed"
    end
  end

  describe "site captures share the capture queue (design/FR-269)" do
    @tag subject: "Axonn.Tenancy.FairEngine/capture-s-ten-page-jobs-enqueued-first"
    test "a capture's ten page jobs enqueued first do not hold a later capture back", ctx do
      # Captures all run as the house tenant and carry `capture_id`, not
      # `tenant_id`, so without their own key they are one FIFO partition.
      insert(ctx.queue, ctx.loud, 10, key: "capture_id")
      insert(ctx.queue, ctx.quiet, 1, key: "capture_id")

      assert ctx.quiet in fetch(ctx.queue, 4),
             "a later capture waited behind an earlier one's page jobs"
    end
  end

  describe "fanned-out convergence jobs (OPEN-010)" do
    @tag subject: "Axonn.Tenancy.FairEngine/partitions-on-the-tenant-key-ash-oban-writes"
    test "jobs keyed by `tenant`, as AshOban's fan-out writes them, share capacity", ctx do
      insert(ctx.queue, ctx.loud, 10, key: "tenant")
      insert(ctx.queue, ctx.quiet, 1, key: "tenant")

      assert ctx.quiet in fetch(ctx.queue, 4),
             "a `tenant`-keyed job ranked in the untenanted partition behind another tenant's"
    end
  end
end
