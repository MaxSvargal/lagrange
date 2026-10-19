Code.require_file(
  "../bill_tenants_for_plans_and_tokens/support/billing.exs",
  __DIR__
)

defmodule Axonn.Promoted.CloseOutUsageWithoutDoubleCharging.StaleUnsentReportTest do
  @moduledoc """
  Promoted out of the archived change close-out-usage-without-double-charging.

  `billing/FR-019/S1` -- a report inside the window is resent under its key.
  `billing/FR-019/S2` -- a report past it is a gap, once, and is not resent.
  `billing/FR-019/S3` -- later usage is reported without the stale tokens.
  `billing/FR-019/S4` -- a report of an ended period is a gap at any age.
  """
  # Sync: binds the node-global billing provider config and the Fake's recording.
  use Axonn.Platform.DataCase, async: false

  require Ash.Query

  alias Axonn.Billing.Providers.Fake
  alias Axonn.Promoted.BillTenantsForPlansAndTokens.Billing.Support

  @included Support.included_tokens()

  @moduletag given: [:tenant]
  setup %{tenant: tenant} do
    Support.use_provider(Fake)
    Support.subscribe!(tenant, Support.plan!())
    :ok
  end

  defp calls, do: Enum.map(Fake.calls(:report_usage), fn {_, [_ref, n, key]} -> {n, key} end)

  # The crash between the provider's call and `sent_at`, `hours` ago.
  defp unconfirmed!(tenant, hours) do
    Support.consume!(tenant, @included + 40)
    assert :ok = Axonn.Billing.report_usage()
    assert [{40, _key}] = calls()

    written = DateTime.add(DateTime.utc_now(), -hours, :hour)

    Axonn.Platform.TestRepo.update_all("billing_usage_reports",
      set: [sent_at: nil, inserted_at: written]
    )

    [report] = Ash.read!(Axonn.Billing.UsageReport, authorize?: false)
    report
  end

  defp sent_at(report) do
    Axonn.Billing.UsageReport
    |> Ash.read!(authorize?: false)
    |> Enum.find(&(&1.id == report.id))
    |> Map.fetch!(:sent_at)
  end

  defp gaps(report) do
    event_id = "usage_report:#{report.id}"

    Axonn.Metering.AccountingGap
    |> Ash.Query.filter(source == "billing" and source_event_id == ^event_id)
    |> Ash.read!(authorize?: false)
  end

  describe "billing/FR-019/S1" do
    @tag subject: "Axonn.Billing/report-written-23-hours-ago"
    test "a report written 23 hours ago is resent under the same key, with no gap", ctx do
      report = unconfirmed!(ctx.tenant, 23)

      assert :ok = Axonn.Billing.report_usage()

      # The fake provider keeps one call per key, as the real one does.
      assert [{40, key}] = calls()
      assert key == report.idempotency_key
      assert %DateTime{} = sent_at(report)
      assert gaps(report) == []
    end
  end

  describe "billing/FR-019/S2" do
    @tag subject: "Axonn.Billing/report-written-25-hours-ago"
    test "a report written 25 hours ago is a gap, once, and is not resent", ctx do
      report = unconfirmed!(ctx.tenant, 25)

      assert :ok = Axonn.Billing.report_usage()
      assert [{40, _}] = calls()
      assert sent_at(report) == nil

      assert [gap] = gaps(report)
      assert gap.reason == :late_for_closed_period
      assert gap.reason_detail =~ "40 overage tokens"
      assert gap.reason_detail =~ report.idempotency_key

      assert :ok = Axonn.Billing.report_usage()
      assert [{40, _}] = calls()
      assert [_one] = gaps(report)
    end
  end

  describe "billing/FR-019/S3" do
    @tag subject: "Axonn.Billing/usage-after-stale-report-is"
    test "usage after a stale report is reported without the stale tokens", ctx do
      report = unconfirmed!(ctx.tenant, 25)

      assert :ok = Axonn.Billing.report_usage()
      Support.consume!(ctx.tenant, 10)
      assert :ok = Axonn.Billing.report_usage()
      assert :ok = Axonn.Billing.report_usage()

      assert [40, 10] = calls() |> Enum.map(&elem(&1, 0))
      assert sent_at(report) == nil
      assert [_one] = gaps(report)
    end
  end

  describe "billing/FR-019/S4" do
    @tag subject: "Axonn.Billing/report-of-ended-period-is"
    test "a report of an ended period is a gap even when it is an hour old", ctx do
      %{tenant: t} = ctx
      now = DateTime.utc_now()
      start = DateTime.add(now, -40, :day)

      Support.deliver!(t, Support.plan!(), :active,
        period_start: start,
        period_end: DateTime.add(now, -1, :day)
      )

      {:ok, report} =
        Axonn.Billing.record_usage_report(
          %{
            tenant_id: t.id,
            period_start: start,
            cumulative_tokens: 40,
            reported_tokens: 40,
            idempotency_key: Axonn.Billing.UsageReporter.key(t.id, start, 40)
          },
          tenant: t.id,
          authorize?: false
        )

      assert :ok = Axonn.Billing.report_usage()
      assert :ok = Axonn.Billing.report_usage()

      assert calls() == []
      assert sent_at(report) == nil
      assert [_one] = gaps(report)
    end
  end
end
