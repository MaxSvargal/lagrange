defmodule Lagrange.ModelAccess.EnqueueFailureTest do
  @moduledoc """
  A unit that never reaches the queue is still recorded.

  `FR-021b` puts the consumption write behind `Lagrange.Metering.Workers.MeteringWriter`,
  and that worker turns an exhausted write into an `AccountingGap` -- so the
  loss modes *inside* the queue are covered. The step before it was not:
  the metering handler piped into `Oban.insert/1` and discarded the result,
  so a refused insert produced no row, no gap and no log.

  `FR-029e` makes an `AccountingGap` the sole detection mechanism for an
  under-recorded account, and `FR-029d` forbids reconciling against telemetry.
  A unit lost here is therefore not merely unrecorded -- there is no later
  reading of any source that would notice it was ever expected.

  ## The oracle

  The attribution carries a `run_ref` the ledger cannot serialise, so
  `Oban.insert/1` refuses the job for a reason no retry fixes. Every other
  fact about the invocation is ordinary: the tenant is known, the funding
  source is established, the usage is readable. The old code answered that
  with silence.
  """
  use Lagrange.Platform.DataCase, async: true

  require Ash.Query

  alias Lagrange.Metering
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    admin = Generators.Accounts.platform_admin()

    %{admin: admin, tenant: "tenant-#{System.unique_integer([:positive])}"}
  end

  # A unit the queue will refuse.
  #
  # `Lagrange.ModelAccess.Consumption.record_delegated/3` types what it reads off the harness's
  # lines, but carries the caller's attribution through as an open map. A `pid`
  # as `run_ref` has no JSON representation, so `Oban.insert/1` refuses it. The
  # failure asserted is the treatment of a refused insert, whatever refused it.
  defp unserialisable(tenant_ref) do
    Lagrange.ModelAccess.Consumption.record_delegated(
      %{tenant_ref: tenant_ref, run_ref: self()},
      events(),
      :completed
    )
  end

  # The same invocation with nothing wrong with it, through the production
  # emitter the CLI backend calls.
  defp meter(tenant_ref) do
    run_ref = "run-#{System.unique_integer([:positive])}"

    Lagrange.ModelAccess.Consumption.record_delegated(
      %{tenant_ref: tenant_ref, run_ref: run_ref},
      events(),
      :completed
    )

    run_ref
  end

  defp events do
    [
      %{
        "type" => "system",
        "subtype" => "init",
        "apiKeySource" => "ANTHROPIC_API_KEY",
        "model" => "claude-sonnet-4-5-20250929",
        "session_id" => "sess-#{System.unique_integer([:positive])}"
      },
      %{
        "type" => "result",
        "subtype" => "success",
        "is_error" => false,
        "session_id" => "sess-#{System.unique_integer([:positive])}",
        "uuid" => Ash.UUID.generate(),
        "total_cost_usd" => 0.0021,
        "usage" => %{"input_tokens" => 100, "output_tokens" => 20}
      }
    ]
  end

  defp gaps(tenant, admin) do
    Metering.AccountingGap
    |> Ash.Query.filter(tenant_ref == ^tenant)
    |> Ash.read!(actor: admin)
  end

  defp records(run_ref, admin) do
    Metering.ConsumptionRecord
    |> Ash.Query.filter(run_ref == ^run_ref)
    |> Ash.read!(actor: admin)
  end

  defp tenant_records(tenant_ref, admin) do
    Metering.ConsumptionRecord
    |> Ash.Query.filter(tenant_ref == ^tenant_ref)
    |> Ash.read!(actor: admin)
  end

  describe "🔒 an enqueue the queue refuses (FR-021b, FR-029e)" do
    @tag criterion: "metering/FR-004/S1"
    @tag subject: "metering/FR-004/becomes-accounting-gap-rather-than"
    test "becomes an accounting gap rather than nothing", ctx do
      assert :ok = unserialisable(ctx.tenant)

      # Nothing was queued, so draining is what proves it: a job that had
      # landed would produce the row here.
      assert :ok = Lagrange.Platform.Test.settle()

      assert tenant_records(ctx.tenant, ctx.admin) == [],
             "the job was refused, so no consumption row can exist -- if one does, " <>
               "this test is no longer exercising a failing enqueue"

      recorded = gaps(ctx.tenant, ctx.admin)

      assert recorded != [],
             "a consumption unit was refused by the queue and vanished: no row, and no " <>
               "gap either. FR-029e makes the gap the only thing that would ever notice."

      assert Enum.any?(recorded, &(&1.reason == :write_failed)),
             "gaps were recorded but none names the failed write: " <>
               inspect(Enum.map(recorded, & &1.reason))
    end

    @tag criterion: "metering/FR-004/S1"
    @tag subject: "metering/FR-004/does-not-take-invocation-s"
    test "does not take the invocation's other units down with it", ctx do
      # One invocation enqueues a `:requests` row and one row per token
      # counter. The unencodable value rides on every one of them here, so what
      # this asserts is that each failed on its own account rather than the
      # first raising out through the handler and cancelling the rest.
      assert :ok = unserialisable(ctx.tenant)

      assert tenant_records(ctx.tenant, ctx.admin) == []

      assert length(gaps(ctx.tenant, ctx.admin)) >= 2,
             "only one unit was accounted for; the rest of the invocation was lost when " <>
               "the first one failed"
    end

    @tag criterion: "metering/FR-004/S1"
    @tag subject: "metering/FR-004/enqueue-succeeds-still-writes-rows"
    test "and an enqueue that succeeds still writes rows, not gaps", ctx do
      # The control. Without it, a handler that recorded a gap for every unit
      # unconditionally would pass both tests above.
      run_ref = meter(ctx.tenant)

      assert :ok = Lagrange.Platform.Test.settle()

      assert records(run_ref, ctx.admin) != []
      assert gaps(ctx.tenant, ctx.admin) == []
    end
  end
end
