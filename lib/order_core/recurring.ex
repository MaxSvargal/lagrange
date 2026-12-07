defmodule OrderCore.Recurring do
  @moduledoc """
  A plan line's subscription (`billing/FR-1966`): the first payment saved
  the method at the provider, each period renews by charging it through
  `PaymentProviders.Renewal`, and periods follow `PaymentProviders.Period`.

  Access is `:active` until the period's end, `:past_due` for 3 days after
  a failed renewal (retried on days 1 and 3), then `:ended`. A cancelled
  subscription keeps access to the end of its paid period and is never
  charged again.
  """

  alias OrderCore.{Line, Order, Store}
  alias PaymentProviders.{Period, Renewal}

  @day 86_400
  @grace_days 3
  @retry_days %{1 => 1, 2 => 3}

  @type access :: :active | :past_due | :ended

  @doc """
  Starts the subscription of a paid order's plan `line` (its `opts` name
  the `:interval`, `:month` or `:year`) on the saved `method`. Options:
  `:now`.
  """
  @spec subscribe(Store.t(), Order.t(), Line.t(), String.t(), keyword()) :: {:ok, map()}
  def subscribe(store, %Order{} = order, %Line{} = line, method, opts \\ []) do
    now = Keyword.get(opts, :now, DateTime.utc_now())
    interval = line.opts |> Keyword.get(:interval, :month) |> to_string()

    subscription = %{
      id: order.id <> ":" <> line.ref,
      order_id: order.id,
      buyer: order.buyer,
      ref: line.ref,
      interval: interval,
      amount: Line.subtotal(line),
      currency: line.currency,
      method: method,
      anchor: now,
      periods: 1,
      period_start: now,
      period_end: Period.shift(now, 1, interval),
      status: :active,
      cancelled_at: nil,
      failures: 0,
      retry_at: nil,
      charge: nil
    }

    :ok = Store.write(store, {:subscription, subscription.id}, subscription)
    {:ok, subscription}
  end

  @doc "The buyer's access through subscription `id` at `now`."
  @spec access(Store.t(), String.t(), DateTime.t()) :: access()
  def access(store, id, now) do
    case Store.get(store, {:subscription, id}) do
      nil -> :ended
      subscription -> access_of(subscription, now)
    end
  end

  defp access_of(%{status: :ended}, _now), do: :ended

  defp access_of(%{period_end: period_end} = subscription, now) do
    cond do
      DateTime.compare(now, period_end) == :lt -> :active
      subscription.cancelled_at -> :ended
      DateTime.compare(now, grace_end(subscription)) != :lt -> :ended
      subscription.status == :past_due -> :past_due
      true -> :active
    end
  end

  @doc "Cancels subscription `id` at `now`: access runs to the period's end."
  @spec cancel(Store.t(), String.t(), DateTime.t()) :: {:ok, map()} | {:error, :not_found}
  def cancel(store, id, now) do
    update(store, id, fn subscription ->
      {:ok, %{subscription | cancelled_at: subscription.cancelled_at || now}}
    end)
  end

  @doc """
  Renews, retries or ends every subscription due at `now` through
  `provider`, answering the ones it changed.
  """
  @spec renew_due(Store.t(), module(), DateTime.t()) :: [map()]
  def renew_due(store, provider, now) do
    for {{:subscription, id}, subscription} <- Store.list(store, :subscription),
        due?(subscription, now),
        {:ok, changed} <- [update(store, id, &step(&1, provider, now))],
        changed != subscription,
        do: changed
  end

  defp due?(%{status: :ended}, _now), do: false
  defp due?(%{retry_at: %DateTime{} = at}, now), do: DateTime.compare(now, at) != :lt
  defp due?(%{period_end: period_end}, now), do: DateTime.compare(now, period_end) != :lt

  defp step(subscription, provider, now) do
    cond do
      subscription.cancelled_at ->
        {:ok, %{subscription | status: :ended, retry_at: nil}}

      DateTime.compare(now, grace_end(subscription)) == :gt ->
        {:ok, %{subscription | status: :ended, retry_at: nil}}

      true ->
        charge(subscription, provider)
    end
  end

  defp charge(subscription, provider) do
    charge =
      subscription.charge ||
        %{
          id: subscription.id,
          subscription_id: subscription.id,
          period_start: subscription.period_end,
          attempt: subscription.failures + 1,
          method: subscription.method,
          amount: subscription.amount,
          currency: subscription.currency,
          ref: nil
        }

    case Renewal.step(provider, charge, fn charge, changes ->
           {:ok, Map.merge(charge, changes)}
         end) do
      {:paid, _charge} -> {:ok, renewed(subscription)}
      {:declined, _charge, _reason} -> {:ok, failed(subscription)}
      {:pending, charge} -> {:ok, %{subscription | charge: charge}}
      {:requires_action, charge, _url} -> {:ok, %{subscription | charge: charge}}
      {:mismatch, charge, _payment} -> {:ok, %{subscription | charge: charge}}
      {:error, _reason} -> {:ok, subscription}
    end
  end

  defp renewed(subscription) do
    periods = subscription.periods + 1

    %{
      subscription
      | periods: periods,
        period_start: subscription.period_end,
        period_end: Period.shift(subscription.anchor, periods, subscription.interval),
        status: :active,
        failures: 0,
        retry_at: nil,
        charge: nil
    }
  end

  defp failed(subscription) do
    failures = subscription.failures + 1

    case Map.fetch(@retry_days, failures) do
      {:ok, days} ->
        %{
          subscription
          | status: :past_due,
            failures: failures,
            retry_at: DateTime.add(subscription.period_end, days * @day),
            charge: nil
        }

      :error ->
        %{subscription | status: :ended, failures: failures, retry_at: nil, charge: nil}
    end
  end

  defp grace_end(subscription), do: DateTime.add(subscription.period_end, @grace_days * @day)

  defp update(store, id, fun) do
    Store.transaction(store, fn tx ->
      :ok = Store.lock(tx, {:subscription, id})

      with %{} = subscription <- Store.get(tx, {:subscription, id}) || {:error, :not_found},
           {:ok, changed} <- fun.(subscription) do
        :ok = Store.put(tx, {:subscription, id}, changed)
        {:ok, changed}
      end
    end)
  end
end
