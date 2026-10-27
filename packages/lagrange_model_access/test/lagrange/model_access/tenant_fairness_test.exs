defmodule Lagrange.ModelAccess.TenantFairnessTest do
  @moduledoc """
  A provider rate limit affecting one tenant does not stop another tenant's
  runs from starting and completing, and the rate limit is reported as a
  provider refusal rather than as a defect in generated work.

  ## Why this file exists when both halves are already tested

  `fair_engine_test.exs` proves the engine shares capacity across tenants.
  `refusal_classification_test.exs` proves a rate limit is
  classified as a provider refusal and contributes no failure reason.
  Both pass, and **neither one is `SC-010`**.

  `SC-010` is the conjunction: *under a provider rate limit affecting one
  tenant*, other tenants continue. The two mechanisms are independent -- the
  engine partitions by `args->>'tenant_id'` and knows nothing about providers;
  the refusal vocabulary is a pure classification and knows nothing about
  queues -- so nothing that exists makes their conjunction hold. It has to be
  observed.

  ⚠️ The failure this guards is specific and plausible: a rate-limited tenant
  whose jobs are **retried aggressively** (which `FR-007` mandates, since every
  refusal reason is retriable by construction) becomes exactly the loud tenant
  `FR-006` forbids. Retriability and fairness pull in opposite directions, and
  `SC-010` is the statement that fairness wins. A rate limit is the one
  condition that *manufactures* a backlog out of a tenant that was not
  otherwise busy.

  ## What it drives, and what it does not

  It drives the **real** `Oban.Engine.fetch_jobs/3` against the configured
  engine, for the reason `fair_engine_test.exs` documents: a reproduced query
  cannot see a runtime error in the engine, and the first working
  implementation had one.

  It does **not** drive a real provider. `refusal_classification_test.exs`
  already measures the live CLI's behaviour under an invalid key (R28); repeating
  that here would test the provider, not the conjunction. What this file needs
  from the refusal is only that it is *classified* as one, which is a pure
  function.
  """
  use Lagrange.Platform.DataCase, async: true

  import Ecto.Query

  alias Lagrange.ModelAccess.Backend

  # Matches the producer demand `fair_engine_test.exs` uses, and the configured
  # queue concurrency it stands in for.
  @demand 10

  defp insert(queue, tenant_id, count, opts \\ []) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    priority = Keyword.get(opts, :priority, 0)

    rows =
      for _ <- 1..count do
        %{
          state: "available",
          queue: queue,
          worker: "Probe",
          args: %{"tenant_id" => tenant_id},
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

  defp fetch(queue, demand \\ @demand) do
    meta = %{
      queue: queue,
      limit: demand,
      paused: false,
      node: "fairness-test",
      uuid: Ecto.UUID.generate()
    }

    {:ok, {_meta, jobs}} = Oban.Engine.fetch_jobs(Oban.config(), meta, %{})
    Enum.map(jobs, & &1.args["tenant_id"])
  end

  setup do
    %{
      queue: "sc010_#{System.unique_integer([:positive])}",
      limited: "limited-#{System.unique_integer([:positive])}",
      healthy: "healthy-#{System.unique_integer([:positive])}"
    }
  end

  describe "🔒 a rate-limited tenant does not stop another (SC-010)" do
    @tag subject: "Lagrange.ModelAccess.Backend/healthy-tenant-still-starts-work"
    test "a healthy tenant still starts work while a limited tenant retries", ctx do
      # The rate-limited tenant's retries, modelled as what they actually are
      # in the queue: available jobs, enqueued first, at the same priority.
      #
      # ⚠️ Modelled as a BACKLOG rather than as a mocked provider, because the
      # backlog is the whole mechanism by which one tenant's rate limit could
      # deny another's work. A test that mocked a 429 and asserted the other
      # tenant's function still returns would prove nothing about scheduling --
      # it would prove the two calls are separate function calls.
      insert(ctx.queue, ctx.limited, 40)
      insert(ctx.queue, ctx.healthy, 2)

      tenants = fetch(ctx.queue)

      assert ctx.healthy in tenants, """
      a healthy tenant could not start a run while another tenant was
      rate-limited and retrying (SC-010, FR-006).

      `FR-007` makes every refusal retriable, so a rate-limited tenant
      manufactures a backlog. `FR-006` forbids that backlog from denying
      another tenant's ability to start -- which is precisely what a retry
      storm does under FIFO.
      """

      assert Enum.count(tenants, &(&1 == ctx.healthy)) == 2, """
      the healthy tenant started only some of its work. `SC-010` says other
      tenants' runs "continue to start and complete" -- partial admission while
      capacity remains is the starvation, slowed down.
      """
    end

    @tag subject: "Lagrange.ModelAccess.Backend/starvation-real-without-engine-control"
    test "🔒 the starvation is real without the engine -- the control", ctx do
      # ⚠️ Without this, the test above passes on any host where the backlog
      # happened not to fill the batch, and would keep passing if the engine
      # were removed entirely. It asserts the stock FIFO ordering DOES starve,
      # so there is a defect for the engine to be fixing.
      insert(ctx.queue, ctx.limited, 40)
      insert(ctx.queue, ctx.healthy, 2)

      fifo =
        from(j in "oban_jobs",
          where: j.state == "available" and j.queue == ^ctx.queue,
          order_by: [asc: j.priority, asc: j.scheduled_at, asc: j.id],
          limit: @demand,
          select: fragment("?->>'tenant_id'", j.args)
        )
        |> Repo.all()

      refute ctx.healthy in fifo, """
      the stock FIFO ordering (`basic.ex:96-103`) did NOT starve the healthy
      tenant here, so this scenario contains no defect for the fair engine to
      fix and the assertion above proves nothing.
      """
    end

    @tag subject: "Lagrange.ModelAccess.Backend/limited-tenant-keeps-capacity-fairness"
    test "the limited tenant keeps its capacity -- fairness is not throttling", ctx do
      # ⚠️ `SC-010` protects the OTHER tenants; it does not license punishing
      # the rate-limited one. A rate limit is the provider's, not the
      # platform's, and a platform that additionally throttled the tenant would
      # be converting a provider refusal into a platform-imposed one -- which
      # `FR-007` forbids reporting as anything but the provider's.
      insert(ctx.queue, ctx.limited, 40)

      tenants = fetch(ctx.queue)

      assert Enum.frequencies(tenants) == %{ctx.limited => @demand}, """
      the rate-limited tenant was given less than full capacity with no
      competitor present. Withholding slots from a tenant because its provider
      is rate-limiting it is a capacity regression sold as fairness.
      """
    end
  end

  describe "🔒 the rate limit is a refusal, not a defect in the work (FR-007)" do
    @tag subject: "Lagrange.ModelAccess.Backend/rate-limit-classifies-provider-refusal"
    test "a rate limit classifies as a provider refusal", ctx do
      refusal = Backend.refusal(:rate_limit, "429 from provider for #{ctx.limited}")

      assert Backend.refusal?(refusal)
      assert refusal.reason == :rate_limit

      assert refusal.retriable?, """
      a rate limit was reported as non-retriable. `FR-007` names rate limit
      among the refusals precisely because retrying resolves it -- a client
      told otherwise gives up on work that would have succeeded.
      """
    end

    @tag subject: "Lagrange.ModelAccess.Backend/execution-failure-laundered-refusal"
    test "🔒 an execution failure is NOT laundered into a refusal", _ctx do
      # The control for the assertion above, and the direction that actually
      # costs something. If `refusal?/1` were widened to admit an outcome,
      # every failing run would become retriable and no defect would ever be
      # recorded -- a suite of green runs over broken output.
      refute Backend.refusal?(:failed)
      refute Backend.refusal?(:crashed)
      refute Backend.refusal?({:error, :rate_limit})
    end

    @tag subject: "Lagrange.ModelAccess.Backend/refusal-vocabulary-exactly-four-fr"
    test "the refusal vocabulary is exactly the four FR-007 names", _ctx do
      # Guards the tests above from passing vacuously against a vocabulary that
      # quietly grew a non-retriable member -- at which point `retriable?` on
      # the struct stops being true by construction.
      assert Enum.sort(Backend.refusal_reasons()) ==
               Enum.sort([:rate_limit, :quota, :outage, :authentication])
    end
  end
end
