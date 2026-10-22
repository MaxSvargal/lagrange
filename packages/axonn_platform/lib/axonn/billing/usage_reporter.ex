defmodule Axonn.Billing.UsageReporter do
  @moduledoc """
  Reports platform-funded tokens above each subscribed tenant's allowance.

  For the current period it totals the tenant's `:platform_supplied` tokens,
  takes what exceeds `included_tokens`, subtracts what earlier runs reported,
  and reports the difference under `sha256(tenant, period start, cumulative
  overage)`. Reruns and concurrent runs make the same call, which the
  provider deduplicates.

  The report is written unsent before the provider call and marked sent
  after. The next run resends an unsent report unchanged before computing
  anything new, so a crash never bills a slice twice. A lock on the tenant's
  period serialises choosing and writing a slice.

  A period's total is read over `[start, end)` however late the renewal is
  applied (`billing/FR-015`). An unsent report whose period has closed,
  overage of a closed period that was not reported before it closed, and
  consumption recorded after its period closed, are each recorded once as an
  `AccountingGap` with `:late_for_closed_period` rather than billed into
  another period.

  A canceled subscription's last period, from its start to the earlier of
  its end and the cancellation, is closed out the same way for a month after
  the cancellation (`billing/FR-018`). An unsent report older than the
  provider's duplicate window is recorded as a gap and never resent
  (`billing/FR-019`).
  """
  require Ash.Query
  require Logger

  alias Axonn.Billing
  alias Axonn.Billing.BillingAccount
  alias Axonn.Billing.Subscription
  alias Axonn.Billing.UsageReport
  alias Axonn.Checksum

  # Arbitrary, fixed, and Axonn's, like every advisory lock namespace: one
  # tenant's period at a time.
  @lock_namespace 0x4158_4E30

  # How long the provider recognises a key as a repeat; Stripe's is 24 hours.
  @resend_window_seconds 24 * 3600

  @close_out_days 35

  @spec run() :: :ok
  def run do
    case Billing.provider() do
      nil -> :ok
      provider -> run(provider, DateTime.utc_now())
    end
  end

  defp run(provider, now) do
    subscriptions = live_subscriptions(provider.key())
    accounts = accounts(provider.key(), Enum.map(subscriptions, & &1.tenant_id))

    record_unsent_in_closed_periods(subscriptions)
    close_out_canceled(provider.key(), now)

    # One tenant's failure is logged and leaves the others reported; the next
    # hour retries it with the same key.
    Enum.each(subscriptions, fn subscription ->
      with %BillingAccount{} = account <- Map.get(accounts, subscription.tenant_id),
           :ok <- close_out_earlier_periods(subscription),
           :ok <- report(provider, account, subscription, now),
           :ok <- record_late(subscription.tenant_id, subscription.current_period_start) do
        :ok
      else
        nil ->
          Logger.warning("billing: no customer for subscribed tenant #{subscription.tenant_id}")

        {:error, reason} ->
          Logger.error(
            "billing: usage report for #{subscription.tenant_id} failed: #{inspect(reason)}"
          )
      end
    end)
  end

  defp live_subscriptions(provider_key) do
    Subscription
    |> Ash.Query.filter(provider == ^provider_key and status in [:active, :past_due])
    |> Ash.Query.load(:plan)
    |> Ash.read!(authorize?: false)
  end

  defp accounts(provider_key, tenant_ids) do
    BillingAccount
    |> Ash.Query.filter(provider == ^provider_key and tenant_id in ^tenant_ids)
    |> Ash.read!(authorize?: false)
    |> Map.new(&{&1.tenant_id, &1})
  end

  # A repeated slice is followed by one more pass: the consumption that
  # arrived after it is still unreported.
  defp report(provider, account, subscription, now) do
    with {:ok, {kind, %UsageReport{} = slice}} <- claim(subscription, now),
         :ok <-
           provider.report_usage(
             account.customer_ref,
             slice.reported_tokens,
             slice.idempotency_key
           ),
         {:ok, _sent} <-
           Billing.mark_usage_report_sent(slice,
             tenant: subscription.tenant_id,
             authorize?: false
           ) do
      if kind == :repeat, do: report(provider, account, subscription, now), else: :ok
    else
      {:ok, :nothing} -> :ok
      {:error, _reason} = error -> error
    end
  end

  # Under the period's lock: the oldest unsent report still inside the
  # provider's duplicate window if there is one, else a new report of what the
  # sent and unsent reports do not yet cover.
  defp claim(subscription, now) do
    tenant_id = subscription.tenant_id
    period_start = subscription.current_period_start

    Axonn.AdvisoryLock.with_lock(
      UsageReport,
      period_lock(tenant_id, period_start),
      fn ->
        with {:ok, reports} <- reports(tenant_id, period_start) do
          closed? = DateTime.compare(now, subscription.current_period_end) != :lt
          unsent = Enum.filter(reports, &is_nil(&1.sent_at))
          {stale, fresh} = Enum.split_with(unsent, &stale?(&1, now))

          if closed?,
            do: Enum.each(unsent, &record_unsent_gap(&1, :closed)),
            else: Enum.each(stale, &record_unsent_gap(&1, :stale))

          case fresh do
            [oldest | _] when not closed? ->
              {:ok, {:repeat, oldest}}

            _none_to_repeat ->
              claim_new(subscription, closed?, Enum.sum_by(reports, & &1.reported_tokens))
          end
        end
      end
    )
  end

  defp claim_new(subscription, closed?, already) do
    period_start = subscription.current_period_start
    period_end = subscription.current_period_end

    with {:ok, totals} <-
           Axonn.Metering.period_totals(
             to_string(subscription.tenant_id),
             period_start,
             period_end,
             authorize?: false
           ) do
      _ = Axonn.Billing.PeriodStanding.of(subscription.tenant_id)
      overage = overage(totals, subscription, period_start)
      diff = overage - already

      cond do
        diff <= 0 ->
          {:ok, :nothing}

        closed? ->
          record_tail_gap(subscription.tenant_id, period_start, period_end, diff)
          {:ok, :nothing}

        true ->
          with {:ok, report} <-
                 Billing.record_usage_report(
                   %{
                     tenant_id: subscription.tenant_id,
                     period_start: period_start,
                     cumulative_tokens: overage,
                     reported_tokens: diff,
                     idempotency_key: key(subscription.tenant_id, period_start, overage)
                   },
                   tenant: subscription.tenant_id,
                   authorize?: false
                 ),
               do: {:ok, {:new, report}}
      end
    end
  end

  # A canceled subscription is not billed any more, so its last period never
  # shows up as the current one: its unreported tail and late records are
  # closed out from the cancellation, for a month, and recorded as gaps.
  defp close_out_canceled(provider_key, now) do
    horizon = DateTime.add(now, -@close_out_days, :day)

    Subscription
    |> Ash.Query.filter(
      provider == ^provider_key and status == :canceled and provider_updated_at >= ^horizon
    )
    |> Ash.Query.load(:plan)
    |> Ash.read!(authorize?: false)
    |> Enum.each(fn subscription ->
      ended =
        Enum.min([subscription.current_period_end, subscription.provider_updated_at], DateTime)

      with true <- DateTime.compare(now, ended) != :lt,
           :ok <- close_out_earlier_periods(subscription),
           :ok <- close_out(subscription, subscription.current_period_start, ended),
           :ok <- record_late(subscription.tenant_id, ended) do
        :ok
      else
        false ->
          :ok

        {:error, reason} ->
          Logger.error(
            "billing: close-out of canceled #{subscription.tenant_id} failed: #{inspect(reason)}"
          )
      end
    end)
  end

  # A period the mirror has moved past: each earlier `period_start` a report
  # names ends where the next one starts, and its overage beyond what its
  # reports cover is a gap, never a report.
  defp close_out_earlier_periods(subscription) do
    tenant_id = subscription.tenant_id
    current = subscription.current_period_start

    starts =
      UsageReport
      |> Ash.Query.filter(period_start < ^current)
      |> Ash.Query.sort(period_start: :asc)
      |> Ash.Query.select([:period_start])
      |> Ash.Query.set_tenant(tenant_id)
      |> Ash.read!(authorize?: false)
      |> Enum.map(& &1.period_start)
      |> Enum.uniq()

    starts
    |> Enum.zip(Enum.drop(starts, 1) ++ [current])
    |> Enum.reduce_while(:ok, fn {from, to}, :ok ->
      case close_out(subscription, from, to) do
        :ok -> {:cont, :ok}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
  end

  defp close_out(subscription, from, to) do
    tenant_id = subscription.tenant_id

    Axonn.AdvisoryLock.with_lock(UsageReport, period_lock(tenant_id, from), fn ->
      with {:ok, totals} <-
             Axonn.Metering.period_totals(to_string(tenant_id), from, to, authorize?: false),
           {:ok, reports} <- reports(tenant_id, from) do
        overage = overage(totals, subscription, from)
        tail = overage - Enum.sum_by(reports, & &1.reported_tokens)
        if tail > 0, do: record_tail_gap(tenant_id, from, to, tail)
        :ok
      end
    end)
  end

  # Tokens past the allowance less the credits grants paid (`billing/FR-023`).
  defp overage(totals, subscription, period_start) do
    drawn =
      Axonn.Billing.CreditPacks.drawn(subscription.tenant_id, period_start) *
        Axonn.Tenancy.Plans.tokens_per_credit()

    max(totals.platform_supplied - subscription.plan.included_tokens - drawn, 0)
  end

  defp record_tail_gap(tenant_id, period_start, period_end, tokens) do
    start = DateTime.to_iso8601(period_start)

    record_gap_once("period_tail:#{tenant_id}:#{start}", tenant_id, %{
      reason_detail:
        "#{tokens} overage tokens for the period starting #{start} were not reported " <>
          "before the period closed",
      occurred_at: period_end
    })
  end

  defp period_lock(tenant_id, period_start),
    do: {@lock_namespace, "#{tenant_id}|#{DateTime.to_iso8601(period_start)}"}

  # Unsent reports whose period is not a live subscription's current one
  # (ended or rolled over) become a one-time accounting gap, since sending
  # them would bill tokens into the wrong period.
  defp record_unsent_in_closed_periods(subscriptions) do
    live = Enum.map(subscriptions, & &1.tenant_id)

    UsageReport
    |> Ash.Query.filter(is_nil(sent_at) and tenant_id not in ^live)
    |> Ash.read!(authorize?: false)
    |> Enum.each(&record_unsent_gap_locked/1)

    Enum.each(subscriptions, fn subscription ->
      UsageReport
      |> Ash.Query.filter(is_nil(sent_at) and period_start != ^subscription.current_period_start)
      |> Ash.Query.set_tenant(subscription.tenant_id)
      |> Ash.read!(authorize?: false)
      |> Enum.each(&record_unsent_gap_locked/1)
    end)
  end

  defp record_unsent_gap_locked(report) do
    Axonn.AdvisoryLock.with_lock(
      UsageReport,
      period_lock(report.tenant_id, report.period_start),
      fn -> record_unsent_gap(report, :closed) end
    )
  end

  defp stale?(report, now),
    do: DateTime.diff(now, report.inserted_at, :second) >= @resend_window_seconds

  defp record_unsent_gap(report, why) do
    record_gap_once("usage_report:#{report.id}", report.tenant_id, %{
      reason_detail:
        "#{report.reported_tokens} overage tokens for the period starting " <>
          "#{DateTime.to_iso8601(report.period_start)} were not confirmed sent " <>
          unsent_reason(why) <> " (key #{report.idempotency_key})",
      occurred_at: report.inserted_at
    })
  end

  defp unsent_reason(:closed), do: "before the period closed"

  defp unsent_reason(:stale),
    do: "within the provider's duplicate window and are not resent"

  defp record_gap_once(event_id, tenant_id, %{reason_detail: detail, occurred_at: at}) do
    recorded? =
      Axonn.Metering.AccountingGap
      |> Ash.Query.filter(
        source == "billing" and reason == :late_for_closed_period and
          source_event_id == ^event_id
      )
      |> Ash.exists?(authorize?: false)

    unless recorded? do
      Axonn.Metering.record_accounting_gap!(
        %{
          source: "billing",
          source_event_id: event_id,
          tenant_ref: to_string(tenant_id),
          reason: :late_for_closed_period,
          reason_detail: detail,
          occurred_at: at
        },
        authorize?: false
      )
    end

    :ok
  end

  defp reports(tenant_id, period_start) do
    UsageReport
    |> Ash.Query.filter(period_start == ^period_start)
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.Query.set_tenant(tenant_id)
    |> Ash.read(authorize?: false)
  end

  @doc false
  def key(tenant_id, period_start, overage) do
    Checksum.sha256("#{tenant_id}|#{DateTime.to_iso8601(period_start)}|#{overage}")
  end

  # Platform-funded records that belong before `boundary` but were recorded
  # after it: their period was already reported, and is closed.
  defp record_late(tenant_id, boundary) do
    tenant_ref = to_string(tenant_id)

    late =
      Axonn.Metering.ConsumptionRecord
      |> Ash.Query.filter(
        tenant_ref == ^tenant_ref and funding_source == :platform_supplied and
          occurred_at < ^boundary and inserted_at >= ^boundary
      )
      |> Ash.Query.select([:id, :occurred_at, :quantity])
      |> Ash.read!(authorize?: false)

    ids = Enum.map(late, &to_string(&1.id))

    recorded =
      Axonn.Metering.AccountingGap
      |> Ash.Query.filter(
        source == "billing" and reason == :late_for_closed_period and source_event_id in ^ids
      )
      |> Ash.Query.select([:source_event_id])
      |> Ash.read!(authorize?: false)
      |> MapSet.new(& &1.source_event_id)

    late
    |> Enum.reject(&MapSet.member?(recorded, to_string(&1.id)))
    |> Enum.each(fn record ->
      Axonn.Metering.record_accounting_gap!(
        %{
          source: "billing",
          source_event_id: to_string(record.id),
          tenant_ref: tenant_ref,
          reason: :late_for_closed_period,
          reason_detail: "#{record.quantity} tokens recorded after the period closed",
          occurred_at: record.occurred_at
        },
        authorize?: false
      )
    end)
  end
end
