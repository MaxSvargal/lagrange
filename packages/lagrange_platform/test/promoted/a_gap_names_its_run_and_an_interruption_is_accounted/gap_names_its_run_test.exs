defmodule Lagrange.Promoted.AGapNamesItsRunAndAnInterruptionIsAccounted.GapNamesItsRunTest do
  @moduledoc """
  Promoted out of the archived change a-gap-names-its-run-and-an-interruption-is-accounted.

  `metering/FR-032/S1` -- a unit whose write is refused on its last attempt
  becomes a gap that names its run.
  `metering/FR-032/S2` -- a unit the queue refused becomes a gap that names
  its run.
  `metering/FR-032/S3` -- a recording that raised becomes a gap that names
  its run.

  The refusal is a per-token unit carrying a price, which the ledger refuses
  at every attempt; the gap write is production code and the gap is read
  back from the ledger.
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  require Ash.Query

  alias Lagrange.Metering.AccountingGap
  alias Lagrange.Metering.Workers.MeteringWriter

  @moduletag :capture_log

  defp refused_unit(run_ref) do
    %{
      tenant_ref: "tenant-#{System.unique_integer([:positive])}",
      run_ref: run_ref,
      source: "delegated_cli",
      source_event_id: "evt-#{System.unique_integer([:positive])}",
      key_origin: :backend_reported,
      unit: :input_tokens,
      backend_kind: :delegated_cli,
      funding_source: :platform_supplied,
      measurement: :self_reported,
      quantity: Decimal.new(10),
      amount: Decimal.new("1.00"),
      currency: "USD",
      period_start: ~U[2026-10-01 00:00:00.000000Z],
      period_end: ~U[2026-11-01 00:00:00.000000Z],
      occurred_at: ~U[2026-10-12 00:00:00.000000Z]
    }
  end

  defp gaps(source_event_id) do
    AccountingGap
    |> Ash.Query.filter(source_event_id == ^source_event_id)
    |> Ash.read!(authorize?: false)
  end

  describe "metering/FR-032/S1" do
    @tag subject: "Lagrange.Metering.Workers.MeteringWriter/exhausted-write-leaves-gap-that"
    test "an exhausted write leaves a gap that names the run" do
      attrs = refused_unit("run-#{System.unique_integer([:positive])}")
      %{args: args} = MeteringWriter.new_unit(attrs).changes

      assert :ok = perform_job(MeteringWriter, args, attempt: 5)

      assert [gap] = gaps(attrs.source_event_id)
      assert gap.reason == :write_failed
      assert gap.tenant_ref == attrs.tenant_ref

      assert gap.run_ref == attrs.run_ref,
             "the gap for a lost unit carries no run, so the consumption cannot be " <>
               "found by the run that spent it: #{inspect(gap.run_ref)}"
    end
  end

  describe "metering/FR-032/S2" do
    @tag subject: "Lagrange.Metering.Workers.MeteringWriter/unit-queue-refused-leaves-gap"
    test "a unit the queue refused leaves a gap that names the run" do
      attrs = refused_unit("run-#{System.unique_integer([:positive])}")

      assert {:ok, gap} = MeteringWriter.gap(attrs, :queue_refused)
      assert gap.run_ref == attrs.run_ref
      assert [stored] = gaps(attrs.source_event_id)
      assert stored.run_ref == attrs.run_ref
    end
  end
end
