# Promoted on 2026-10-01 from the archived change's contract grader
# openspec/changes/archive/2026-10-01-bill-tenants-for-plans-and-tokens/contract/usage_reporter_test.exs.
# A scenario test stops running the day its change is archived, so the
# file itself is the promotion target.

Code.require_file("support/billing.exs", __DIR__)

defmodule Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.UsageReporterTest do
  @moduledoc """
  `billing/FR-004/S1` -- a second run with no new consumption reports nothing.
  `billing/FR-004/S2` -- usage inside the allowance is not billed.
  `billing/FR-004/S3` -- own-credential usage counts toward neither the
  allowance nor overage.
  """
  # Sync: binds the node-global billing provider config.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Billing.Providers.Fake
  alias Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.Support

  @moduletag given: [:tenant]
  setup %{tenant: tenant} do
    Support.use_provider(Fake)
    Support.subscribe!(tenant, Support.plan!())
    :ok
  end

  defp reported, do: Enum.map(Fake.calls(:report_usage), fn {_, [_ref, n, _key]} -> n end)

  describe "billing/FR-004/S1" do
    @tag subject: "Axonn.Billing/second-run-reports-nothing-new"
    test "the second run reports nothing new", %{tenant: t} do
      Support.consume!(t, Support.included_tokens() + 300)

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == [300]

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == [300]
      assert Ash.count!(Axonn.Billing.UsageReport, authorize?: false) == 1
    end

    @tag subject: "Axonn.Billing/new-consumption-is-reported-as"
    test "new consumption is reported as the difference", %{tenant: t} do
      Support.consume!(t, Support.included_tokens() + 300)
      assert :ok = Axonn.Billing.report_usage()

      Support.consume!(t, 20)
      assert :ok = Axonn.Billing.report_usage()

      assert reported() == [300, 20]
    end
  end

  describe "billing/FR-004/S2" do
    @tag subject: "Axonn.Billing/below-allowance-nothing-is-reported"
    test "below the allowance nothing is reported", %{tenant: t} do
      Support.consume!(t, Support.included_tokens() - 1)
      assert :ok = Axonn.Billing.report_usage()
      assert reported() == []
    end
  end

  describe "billing/FR-004/S3" do
    @tag subject: "Axonn.Billing/tokens-on-tenant-own-credential"
    test "tokens on the tenant's own credential are never billed", %{tenant: t} do
      Support.consume!(t, Support.included_tokens() * 5, :tenant_supplied)
      Support.consume!(t, Support.included_tokens() - 10, :platform_supplied)

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == []
    end
  end
end
