Code.require_file(
  "../bill_tenants_for_plans_and_tokens/support/billing.exs",
  __DIR__
)

defmodule Axonn.Promoted.CloseOutUsageWithoutDoubleCharging.CanceledSubscriptionCloseOutTest do
  @moduledoc """
  Promoted out of the archived change close-out-usage-without-double-charging.

  `billing/FR-018/S1` -- a canceled subscription's unreported tail is a gap, once.
  `billing/FR-018/S2` -- consumption recorded after the cancellation is a gap too.
  `billing/FR-018/S3` -- what was reported before the cancellation is not recorded again.
  `billing/FR-018/S4` -- consumption after the cancellation is not the period's.
  """
  # Sync: binds the node-global billing provider config and the Fake's recording.
  use Axonn.Platform.DataCase, async: false

  require Ash.Query

  alias Axonn.Billing.Providers.Fake
  alias Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.Support
  alias Axonn.Platform.TestSupport.Generators

  @included Support.included_tokens()

  setup do
    Support.use_provider(Fake)
    %{tenant: Generators.Tenancy.active_tenant(), plan: Support.plan!(), now: DateTime.utc_now()}
  end

  defp ago(now, days), do: DateTime.add(now, -days, :day)
  defp ahead(now, days), do: DateTime.add(now, days, :day)

  defp reported, do: Enum.map(Fake.calls(:report_usage), fn {_, [_ref, n, _key]} -> n end)

  defp billing_gaps(tenant) do
    ref = to_string(tenant.id)

    Axonn.Metering.AccountingGap
    |> Ash.Query.filter(
      source == "billing" and tenant_ref == ^ref and reason == :late_for_closed_period
    )
    |> Ash.read!(authorize?: false)
  end

  defp tail_gaps(tenant),
    do:
      Enum.filter(billing_gaps(tenant), &String.starts_with?(&1.source_event_id, "period_tail:"))

  defp period(now), do: [period_start: ago(now, 20), period_end: ahead(now, 10)]

  describe "billing/FR-018/S1" do
    @tag subject: "Axonn.Billing/unreported-tail-of-canceled-period"
    test "an unreported tail of a canceled period is a gap, once, and is not sent", ctx do
      %{tenant: t, plan: p, now: now} = ctx
      period = period(now)
      Support.subscribe!(t, p, period)
      Support.consume!(t, @included + 300, :platform_supplied, now)
      assert {:ok, _} = Support.deliver!(t, p, :canceled, period)

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == []

      assert [gap] = tail_gaps(t)
      assert gap.reason_detail =~ "300 overage tokens"
      assert gap.reason_detail =~ DateTime.to_iso8601(period[:period_start])

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == []
      assert [_one] = tail_gaps(t)
    end
  end

  describe "billing/FR-018/S2" do
    @tag subject: "Axonn.Billing/record-of-period-inserted-after"
    test "a record of the period inserted after the cancellation is a gap, once", ctx do
      %{tenant: t, plan: p, now: now} = ctx
      period = period(now)
      Support.subscribe!(t, p, [occurred_at: ago(now, 2)] ++ period)
      assert {:ok, _} = Support.deliver!(t, p, :canceled, [occurred_at: ago(now, 1)] ++ period)

      assert :ok = Axonn.Billing.report_usage()
      assert billing_gaps(t) == []

      record = Support.consume!(t, @included + 50, :platform_supplied, ago(now, 5))

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == []

      assert [gap | _] =
               Enum.filter(billing_gaps(t), &(&1.source_event_id == to_string(record.id)))

      assert gap.reason_detail =~ "recorded after the period closed"

      before = length(billing_gaps(t))
      assert :ok = Axonn.Billing.report_usage()
      assert length(billing_gaps(t)) == before
      assert reported() == []
    end
  end

  describe "billing/FR-018/S3" do
    @tag subject: "Axonn.Billing/tokens-reported-before-cancellation-leave"
    test "tokens reported before the cancellation leave no gap and send nothing more", ctx do
      %{tenant: t, plan: p, now: now} = ctx
      period = period(now)
      Support.subscribe!(t, p, period)
      Support.consume!(t, @included + 300, :platform_supplied, now)

      assert :ok = Axonn.Billing.report_usage()
      assert reported() == [300]

      assert {:ok, _} = Support.deliver!(t, p, :canceled, period)

      assert :ok = Axonn.Billing.report_usage()
      assert :ok = Axonn.Billing.report_usage()
      assert reported() == [300]
      assert billing_gaps(t) == []
    end
  end

  describe "billing/FR-018/S4" do
    @tag subject: "Axonn.Billing/consumption-after-cancellation-is-not"
    test "consumption after the cancellation is not the canceled period's", ctx do
      %{tenant: t, plan: p, now: now} = ctx
      period = [period_start: ago(now, 40), period_end: ago(now, 10)]
      Support.subscribe!(t, p, [occurred_at: ago(now, 30)] ++ period)
      assert {:ok, _} = Support.deliver!(t, p, :canceled, [occurred_at: ago(now, 20)] ++ period)
      Support.consume!(t, @included + 300, :platform_supplied, ago(now, 15))

      assert :ok = Axonn.Billing.report_usage()

      assert reported() == []
      assert billing_gaps(t) == []
    end
  end
end
