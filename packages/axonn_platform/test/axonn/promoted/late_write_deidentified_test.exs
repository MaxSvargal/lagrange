defmodule Axonn.Promoted.LateMeteringWriteStaysDeidentified.LateWriteDeidentifiedTest do
  @moduledoc """
  Promoted out of the archived change late-metering-write-stays-deidentified.

  `metering/FR-031/S1` -- a unit queued before finalize and written after it
  is stored under the tenant's surrogate.
  `metering/FR-031/S2` -- a gap recorded after finalize carries the surrogate.
  `metering/FR-031/S3` -- a tenant that was not offboarded is untouched.
  `metering/FR-031/S4` -- a replay of the late unit collapses into the same
  row.
  `metering/FR-031/S5` -- a unit stored under the tenant's own id after the
  first rewrite and before the offboarding committed is rewritten once it has.

  The queue is the production one: the unit is inserted through
  `MeteringWriter.new_unit/1`, the tenant is offboarded and finalized through
  the Tenancy actions, and the job is drained afterwards. Every assertion
  reads a stored row back by the identifiers a caller could still hold.
  """
  # Sync: node_global -- finalize runs the metering de-identification key
  use Axonn.Platform.DataCase, async: false

  require Ash.Query

  alias Axonn.Metering.AccountingGap
  alias Axonn.Metering.ConsumptionRecord
  alias Axonn.Metering.Changes.DeidentifyTenantRecords
  alias Axonn.Metering.Workers.MeteringWriter
  alias Axonn.Tenancy
  alias Axonn.Platform.TestSupport.Generators

  @moduletag :capture_log

  setup do
    admin = Generators.Accounts.platform_admin()
    {tenant, _scope} = Generators.Tenancy.tenant_with_scope()

    %{admin: admin, tenant: tenant}
  end

  defp unit(tenant_ref) do
    %{
      tenant_ref: tenant_ref,
      source: "late-write",
      source_event_id: "evt-#{System.unique_integer([:positive])}",
      key_origin: :backend_reported,
      unit: :input_tokens,
      backend_kind: :delegated_cli,
      funding_source: :platform_supplied,
      measurement: :self_reported,
      quantity: Decimal.new(100),
      period_start: ~U[2026-10-01 00:00:00.000000Z],
      period_end: ~U[2026-11-01 00:00:00.000000Z],
      occurred_at: ~U[2026-10-12 00:00:00.000000Z]
    }
  end

  defp finalize!(%{tenant: tenant, admin: admin}) do
    {:ok, tenant} = Tenancy.offboard_tenant(tenant, actor: admin)
    :ok = Tenancy.finalize_offboarding(tenant, actor: admin)
  end

  defp stored(source_event_id) do
    ConsumptionRecord
    |> Ash.Query.filter(source_event_id == ^source_event_id)
    |> Ash.read!(authorize?: false)
  end

  describe "metering/FR-031/S1" do
    @tag subject: "Axonn.Metering.Changes.DeidentifyTenantRecords/unit-queued-before-finalize-is"
    test "a unit queued before finalize is written under the surrogate", ctx do
      attrs = unit(ctx.tenant.id)
      attrs |> MeteringWriter.new_unit() |> Oban.insert!()

      finalize!(ctx)
      Oban.drain_queue(queue: :metering_write)

      assert [record] = stored(attrs.source_event_id)

      refute record.tenant_ref == ctx.tenant.id,
             "a late write stored the offboarded tenant's own id"

      assert record.tenant_ref == DeidentifyTenantRecords.surrogate_for(ctx.tenant.id)
      assert record.tenant_deidentified
      assert Decimal.equal?(record.quantity, Decimal.new(100))
    end
  end

  describe "metering/FR-031/S2" do
    @tag subject:
           "Axonn.Metering.Changes.DeidentifyTenantRecords/gap-recorded-after-finalize-carries"
    test "a gap recorded after finalize carries the surrogate", ctx do
      finalize!(ctx)

      assert {:ok, gap} =
               MeteringWriter.gap(
                 %{source: "late-write", tenant_ref: ctx.tenant.id, run_ref: "run-late"},
                 :late
               )

      refute gap.tenant_ref == ctx.tenant.id
      assert gap.tenant_ref == DeidentifyTenantRecords.surrogate_for(ctx.tenant.id)

      assert [] =
               AccountingGap
               |> Ash.Query.filter(tenant_ref == ^ctx.tenant.id)
               |> Ash.read!(authorize?: false)
    end
  end

  describe "metering/FR-031/S3" do
    @tag subject: "Axonn.Metering.Workers.MeteringWriter/tenant-that-was-not-offboarded"
    test "a tenant that was not offboarded keeps its own reference", ctx do
      attrs = unit(ctx.tenant.id)
      attrs |> MeteringWriter.new_unit() |> Oban.insert!()

      Oban.drain_queue(queue: :metering_write)

      assert [record] = stored(attrs.source_event_id)
      assert record.tenant_ref == ctx.tenant.id
      refute record.tenant_deidentified
    end
  end

  describe "metering/FR-031/S4" do
    @tag subject: "Axonn.Metering.Changes.DeidentifyTenantRecords/replay-of-late-unit-is"
    test "a replay of the late unit is the same row, not a second one", ctx do
      attrs = unit(ctx.tenant.id)

      finalize!(ctx)

      for _replay <- 1..2 do
        attrs |> MeteringWriter.new_unit() |> Oban.insert!()
        Oban.drain_queue(queue: :metering_write)
      end

      assert [one] = stored(attrs.source_event_id)
      assert one.tenant_ref == DeidentifyTenantRecords.surrogate_for(ctx.tenant.id)
    end
  end

  describe "metering/FR-031/S5" do
    @tag subject: "Axonn.Metering.Changes.DeidentifyTenantRecords/row-that-landed-during-finalize"
    test "a row that landed during finalize is rewritten once it commits", ctx do
      attrs = unit(ctx.tenant.id)
      {:ok, tenant} = Tenancy.offboard_tenant(ctx.tenant, actor: ctx.admin)

      landed_during_finalize = fn changeset ->
        Ash.Seed.seed!(ConsumptionRecord, attrs)
        changeset
      end

      assert :ok =
               tenant
               |> Ash.Changeset.for_destroy(:finalize_offboarding, %{}, actor: ctx.admin)
               |> Ash.Changeset.before_action(landed_during_finalize)
               |> Ash.destroy()

      assert [record] = stored(attrs.source_event_id)
      assert record.tenant_ref == DeidentifyTenantRecords.surrogate_for(ctx.tenant.id)
      assert record.tenant_deidentified
    end
  end
end
