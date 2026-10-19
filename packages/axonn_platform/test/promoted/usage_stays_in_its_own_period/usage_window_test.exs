Code.require_file(
  "../bill_tenants_for_plans_and_tokens/support/billing.exs",
  __DIR__
)

defmodule Axonn.Promoted.UsageStaysInItsOwnPeriod.UsageWindowTest do
  @moduledoc """
  Promoted out of the archived change usage-stays-in-its-own-period.

  `billing/FR-015/S1` -- tokens after the end are not the old period's overage.
  `billing/FR-015/S2` -- they count once in the new period.
  `billing/FR-015/S3` -- an unreported tail is a gap, once.
  `billing/FR-015/S4` -- a period still open is reported as before.
  """
  # Sync: binds the node-global billing provider config and the Fake's recording.
  use Axonn.Platform.DataCase, async: false

  require Ash.Query

  alias Axonn.Billing.Providers.Fake
  alias Axonn.Platform.TestSupport.Generators
  alias Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.Support

  @included Support.included_tokens()

  setup do
    Support.use_provider(Fake)
    %{tenant: Generators.Tenancy.active_tenant(), plan: Support.plan!(), now: DateTime.utc_now()}
  end

  defp ago(now, days), do: DateTime.add(now, -days, :day)
  defp ahead(now, days), do: DateTime.add(now, days, :day)

  defp reported, do: Enum.map(Fake.calls(:report_usage), fn {_, [_ref, n, _key]} -> n end)

  defp tail_gaps(tenant) do
    ref = to_string(tenant.id)

    Axonn.Metering.AccountingGap
    |> Ash.Query.filter(
      source == "billing" and tenant_ref == ^ref and reason == :late_for_closed_period and
        like(source_event_id, "period_tail:%")
    )
    |> Ash.read!(authorize?: false)
  end

  describe "billing/FR-015/S1" do
    @tag subject: "Axonn.Billing/tokens-after-end-renewal-unapplied"
    test "tokens after the end, renewal unapplied, are not reported for the old period", ctx do
      %{tenant: t, plan: p, now: now} = ctx
      Support.subscribe!(t, p, period_start: ago(now, 40), period_end: ago(now, 10))
      Support.consume!(t, @included + 300, :platform_supplied, ago(now, 5))

      assert :ok = Axonn.Billing.report_usage()

      assert reported() == []
      assert tail_gaps(t) == []
    end
  end

  describe "billing/FR-015/S2" do
    @tag subject: "Axonn.Billing/same-tokens-count-once-in"
    test "the same tokens count once in the new period after the renewal", ctx do
      %{tenant: t, plan: p, now: now} = ctx
      old_end = ago(now, 10)
      Support.subscribe!(t, p, period_start: ago(now, 40), period_end: old_end)
      Support.consume!(t, @included + 300, :platform_supplied, ago(now, 5))

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == []

      assert {:ok, _} =
               Support.deliver!(t, p, :active,
                 period_start: old_end,
                 period_end: DateTime.add(old_end, 30, :day)
               )

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == [300]

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == [300]
    end
  end

  describe "billing/FR-015/S3" do
    @tag subject: "Axonn.Billing/unreported-tail-of-ended-period"
    test "an unreported tail of an ended period is a gap, once, and is not sent", ctx do
      %{tenant: t, plan: p, now: now} = ctx
      start = ago(now, 40)
      Support.subscribe!(t, p, period_start: start, period_end: ago(now, 10))
      Support.consume!(t, @included + 300, :platform_supplied, ago(now, 20))

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == []

      assert [gap] = tail_gaps(t)
      assert gap.reason_detail =~ "300 overage tokens"
      assert gap.reason_detail =~ DateTime.to_iso8601(start)

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == []
      assert [_one] = tail_gaps(t)
    end

    @tag subject: "Axonn.Billing/renewal-applied-first-still-closes"
    test "a renewal applied first still closes out the old period's tail, once", ctx do
      %{tenant: t, plan: p, now: now} = ctx
      start = ago(now, 20)
      old_end = DateTime.add(now, 1, :second)
      Support.subscribe!(t, p, period_start: start, period_end: old_end)
      Support.consume!(t, @included + 300, :platform_supplied, ago(now, 10))

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == [300]

      Support.consume!(t, 50, :platform_supplied, now)

      receive do
      after
        1_100 -> :ok
      end

      Support.consume!(t, 77, :platform_supplied, DateTime.utc_now())

      assert {:ok, _} =
               Support.deliver!(t, p, :active,
                 period_start: old_end,
                 period_end: DateTime.add(old_end, 30, :day)
               )

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == [300]

      assert [gap] = tail_gaps(t)
      assert gap.reason_detail =~ "50 overage tokens"
      assert gap.reason_detail =~ DateTime.to_iso8601(start)

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == [300]
      assert [_one] = tail_gaps(t)
    end
  end

  describe "billing/FR-015/S4" do
    @tag subject: "Axonn.Billing/inside-period-overage-so-far"
    test "inside the period the overage so far is reported incrementally and once", ctx do
      %{tenant: t, plan: p, now: now} = ctx
      Support.subscribe!(t, p, period_start: ago(now, 1), period_end: ahead(now, 29))
      Support.consume!(t, @included + 300, :platform_supplied, now)

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == [300]

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == [300]

      Support.consume!(t, 20, :platform_supplied, now)
      assert :ok = Axonn.Billing.report_usage()
      assert reported() == [300, 20]
      assert tail_gaps(t) == []
    end
  end
end
