# Promoted on 2026-10-01 from the archived change's contract grader
# openspec/changes/archive/2026-10-01-bill-tenants-for-plans-and-tokens/contract/period_totals_test.exs.
# A scenario test stops running the day its change is archived, so the
# file itself is the promotion target.

Code.require_file("support/billing.exs", __DIR__)

defmodule Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.PeriodTotalsTest do
  @moduledoc """
  `metering/FR-023/S1` -- a record at the boundary counts in the later
  period only.
  `metering/FR-023/S2` -- platform-funded and own-credential consumption are
  totalled separately.
  """
  # Sync: binds the node-global billing provider config.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Platform.TestSupport.Generators
  alias Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.Support

  defp totals(tenant, from, to) do
    {:ok, totals} =
      Axonn.Metering.period_totals(to_string(tenant.id), from, to, authorize?: false)

    totals
  end

  describe "metering/FR-023/S1" do
    @tag subject: "Axonn.Metering/boundary-record-is-in-later"
    @tag given: [:tenant]
    test "the boundary record is in the later period only", %{tenant: tenant} do
      start = ~U[2026-08-01 00:00:00.000000Z]
      boundary = ~U[2026-09-01 00:00:00.000000Z]
      finish = ~U[2026-10-01 00:00:00.000000Z]

      Support.consume!(tenant, 7, :platform_supplied, boundary)
      Support.consume!(tenant, 3, :platform_supplied, DateTime.add(boundary, -1, :microsecond))

      assert totals(tenant, start, boundary).platform_supplied == 3
      assert totals(tenant, boundary, finish).platform_supplied == 7
    end

    @tag subject: "Axonn.Metering/another-tenant-records-are-never"
    @tag given: [:tenant]
    test "another tenant's records are never counted", %{tenant: tenant} do
      other = Generators.Tenancy.active_tenant()
      now = DateTime.utc_now()
      Support.consume!(other, 11, :platform_supplied, now)

      assert totals(tenant, DateTime.add(now, -60), DateTime.add(now, 60)).platform_supplied == 0
    end
  end

  describe "metering/FR-023/S2" do
    @tag subject: "Axonn.Metering/funding-sources-are-reported-apart"
    @tag given: [:tenant]
    test "funding sources are reported apart", %{tenant: tenant} do
      now = DateTime.utc_now()
      Support.consume!(tenant, 100, :platform_supplied, now)
      Support.consume!(tenant, 40, :tenant_supplied, now)
      Support.consume!(tenant, 5, :platform_supplied, now)

      totals = totals(tenant, DateTime.add(now, -60), DateTime.add(now, 60))
      assert totals.platform_supplied == 105
      assert totals.tenant_supplied == 40
      assert totals.subscription_supplied == 0
      assert totals.harness_supplied == 0
    end
  end
end
