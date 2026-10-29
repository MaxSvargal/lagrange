defmodule Lagrange.Tenancy.OffboardingTest do
  @moduledoc """
  Offboarding removes the tenant and **keeps the evidence** (`tenancy/FR-001`,
  002 SC-010, FR-005).

  Tenants share tables (`openspec/adr/0003-two-planes-two-logical-databases.md`),
  so offboarding must leave *no* `tenant_%` schema behind, including one it
  created itself, and the metering record the tenant generated must still be
  readable afterwards. The file fails the moment any tenant schema exists.
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo
  import Lagrange.Platform.TestSupport.Helpers, only: [tenant_schema_count: 0]

  alias Lagrange.Metering
  alias Lagrange.Tenancy
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Platform.TestSupport.NoteWriter

  @period_start ~U[2026-05-01 00:00:00.000000Z]
  @period_end ~U[2026-06-01 00:00:00.000000Z]

  setup do
    %{admin: Generators.Accounts.platform_admin()}
  end

  describe "finalize_offboarding (SC-010, FR-005, `tenancy/FR-001`)" do
    @tag criterion: "tenancy/FR-001/S2"
    @tag subject: "Lagrange.Tenancy/destroys-tenant-without-dropping-schema"
    test "destroys the tenant without dropping a schema or the evidence", %{admin: admin} do
      tenant = Generators.Tenancy.active_tenant()
      spend = consumption_record(tenant, admin)

      assert tenant_schema_count() == 0,
             "provisioning created a per-tenant schema, which `tenancy/FR-001/S1` forbids"

      {:ok, tenant} = Tenancy.offboard_tenant(tenant, actor: admin)
      :ok = Tenancy.finalize_offboarding(tenant, actor: admin)

      assert {:error, _} = Tenancy.get_tenant(tenant.id, actor: admin)

      assert tenant_schema_count() == 0,
             """
             A `tenant_%` schema exists after offboarding.

             `tenancy/FR-001/S2` requires that no `DROP SCHEMA` runs against the
             platform database — which holds trivially only while nothing
             creates one. A schema here means the drop path has somewhere to
             come back to.
             """

      assert retained_amount(spend, admin) == Decimal.new("1.00"),
             """
             The tenant's consumption record did not survive its offboarding.

             `tenancy/FR-001/S2`: metering records remain readable after the
             tenant is gone. De-identification changes who the row names
             (`Lagrange.Metering.Changes.DeidentifyTenantRecords`); it does not
             remove the money.
             """
    end

    @tag criterion: "tenancy/FR-001/S2"
    @tag subject: "Lagrange.Tenancy/leaves-another-tenant-records-untouched"
    test "leaves another tenant's records untouched", %{admin: admin} do
      doomed = Generators.Tenancy.active_tenant()
      survivor = Generators.Tenancy.active_tenant()

      doomed_spend = consumption_record(doomed, admin)
      survivor_spend = consumption_record(survivor, admin)

      {:ok, doomed} = Tenancy.offboard_tenant(doomed, actor: admin)
      :ok = Tenancy.finalize_offboarding(doomed, actor: admin)

      assert {:error, _} = Tenancy.get_tenant(doomed.id, actor: admin)
      assert {:ok, _} = Tenancy.get_tenant(survivor.id, actor: admin)

      assert tenant_ref(survivor_spend, admin) == survivor.id,
             "offboarding one tenant de-identified another tenant's records"

      refute tenant_ref(doomed_spend, admin) == doomed.id,
             "the offboarded tenant's records still name it"
    end

    @tag subject: "Lagrange.Tenancy/offboarding-tenant-yields-scope-before"
    test "an offboarding tenant yields no scope before teardown even runs", %{admin: admin} do
      tenant = Generators.Tenancy.active_tenant()
      {:ok, tenant} = Tenancy.offboard_tenant(tenant, actor: admin)

      # The tenant's data still exists, but it must already be unreachable.
      assert {:error, :tenant_offboarding} = Lagrange.Scope.for_tenant(tenant)
    end
  end

  describe "queued work outliving the tenant (002 T065, spec Edge Cases)" do
    @tag subject: "Lagrange.Tenancy/job-enqueued-before-offboarding-fails"
    test "a job enqueued before offboarding fails fast rather than running for a gone tenant",
         %{admin: admin} do
      tenant = Generators.Tenancy.active_tenant()

      # Enqueued while everything was normal -- this is the realistic case: the
      # work was legitimate when it was scheduled.
      {:ok, _job} =
        Oban.insert(
          NoteWriter.new(%{"tenant_id" => tenant.id, "body" => "queued-before-offboard"})
        )

      {:ok, tenant} = Tenancy.offboard_tenant(tenant, actor: admin)
      :ok = Tenancy.finalize_offboarding(tenant, actor: admin)

      # `:cancel`, not `:error`: retrying cannot help, because the tenant is
      # gone for good. The distinction matters -- an `:error` would leave the
      # job retrying forever against a tenant that will never come back.
      assert {:cancel, :tenant_not_found} =
               perform_job(NoteWriter, %{
                 "tenant_id" => tenant.id,
                 "body" => "queued-before-offboard"
               })
    end

    @tag subject: "Lagrange.Tenancy/job-refused-while-tenant-merely"
    test "the job is refused while the tenant is merely offboarding", %{admin: admin} do
      tenant = Generators.Tenancy.active_tenant()
      {:ok, tenant} = Tenancy.offboard_tenant(tenant, actor: admin)

      # ⚠️ The tenant's rows are all still present, so refusal has to come from
      # scope construction: it is the only thing between a stale job and a
      # tenant on its way out.
      assert {:cancel, :tenant_offboarding} =
               perform_job(NoteWriter, %{"tenant_id" => tenant.id, "body" => "too-late"})
    end
  end

  # --- helpers ---

  defp consumption_record(tenant, admin) do
    {:ok, record} =
      Metering.record_consumption(
        %{
          tenant_ref: tenant.id,
          source: "offboarding-#{System.unique_integer([:positive])}",
          source_event_id: "evt-#{System.unique_integer([:positive])}",
          key_origin: :backend_reported,
          unit: :requests,
          backend_kind: :delegated_cli,
          funding_source: :platform_supplied,
          measurement: :self_reported,
          quantity: Decimal.new(1),
          amount: Decimal.new("1.00"),
          currency: "USD",
          period_start: @period_start,
          period_end: @period_end,
          occurred_at: ~U[2026-05-15 00:00:00.000000Z]
        },
        actor: admin
      )

    record
  end

  # Re-reads by primary key rather than by tenant, which is the only way a
  # caller reconstructing an invoice after offboarding can reach it at all.
  defp reread(record, admin) do
    {:ok, found} = Ash.get(Lagrange.Metering.ConsumptionRecord, record.id, actor: admin)
    found
  end

  defp retained_amount(record, admin), do: reread(record, admin).amount

  defp tenant_ref(record, admin), do: reread(record, admin).tenant_ref
end
