defmodule OrderCore do
  @moduledoc """
  Places, pays, releases and fulfils orders over a `OrderCore.Store`
  (`billing/FR-1961`, `billing/FR-1962`).
  """

  require Logger

  alias OrderCore.{Line, Order, Price, Promo, State, Store}

  @hold_minutes 30

  @doc """
  Places an order of `requests` (`%{source:, ref:, quantity:}`), holding
  every line in one transaction or nothing. Options: `:id`, `:buyer`,
  `:now`, `:hold_minutes` (30), `:delivery`, `:promo` (a code; one that
  does not apply leaves the order at full price with `{:promo, code,
  reason}` in its `notes`), `:pay` (`:full`, `{:deposit, {:percent, p}}`,
  `{:deposit, {:amount, a}}` or `:on_receipt`; `billing/FR-1964`).
  """
  @spec place(Store.t(), [map()], keyword()) ::
          {:ok, Order.t()} | {:error, {:sold_out | :taken | :unavailable, String.t()}}
  def place(store, requests, opts \\ []) do
    now = Keyword.get(opts, :now, DateTime.utc_now())
    id = Keyword.get_lazy(opts, :id, &new_id/0)

    with {:ok, lines} <- price(requests, store) do
      {:ok, placed} = State.next(nil, :place)
      pay = Keyword.get(opts, :pay, :full)

      {:ok, state} =
        if pay == :on_receipt, do: State.next(placed, :on_receipt), else: {:ok, placed}

      Store.transaction(store, fn tx ->
        with :ok <- hold(lines, id, tx) do
          {promo, notes} = promo(tx, opts[:promo], id, opts[:buyer], lines, now)
          totals = Price.total(lines, promo: promo, delivery: opts[:delivery])
          {mode, due} = mode(pay, totals.total)

          order = %Order{
            id: id,
            state: state,
            buyer: opts[:buyer],
            lines: lines,
            totals: totals,
            mode: mode,
            due: due,
            promo: promo && promo.code,
            notes: notes,
            placed_at: now,
            hold_until:
              if(mode != :on_receipt,
                do: DateTime.add(now, Keyword.get(opts, :hold_minutes, @hold_minutes) * 60)
              )
          }

          :ok = Store.put(tx, {:order, id}, order)
          {:ok, order}
        end
      end)
    end
  end

  defp mode(:full, total), do: {:full, total}
  defp mode(:on_receipt, _total), do: {:on_receipt, 0}

  defp mode({:deposit, deposit}, total) do
    amount = Price.deposit(total, deposit)
    {{:deposit, amount}, amount}
  end

  defp promo(_tx, nil, _id, _buyer, _lines, _now), do: {nil, []}

  defp promo(tx, code, id, buyer, lines, now) do
    subtotal = lines |> Enum.map(&Line.subtotal/1) |> Enum.sum()

    case Promo.hold(tx, code, id, buyer, subtotal, now) do
      {:ok, promo} -> {promo, []}
      {:error, reason} -> {nil, [{:promo, Promo.code(code), reason}]}
    end
  end

  @spec get(Store.t(), String.t()) :: Order.t() | nil
  def get(store, id), do: Store.get(store, {:order, id})

  @doc "Moves a placed order to awaiting payment of its `due` amount."
  @spec start_payment(Store.t(), String.t()) :: {:ok, Order.t()} | {:error, term()}
  def start_payment(store, id), do: transition(store, id, :pay)

  @doc """
  Applies a payment fetched from the provider (`%{status:, amount:,
  currency:, ref:}`). A payment for a released order takes its holds again,
  or leaves the order released and starts a refund once through
  `opts[:provider]`.
  """
  @spec payment_fetched(Store.t(), String.t(), map(), keyword()) ::
          {:ok, Order.t()} | {:error, term()}
  def payment_fetched(store, id, payment, opts \\ []) do
    result =
      Store.transaction(store, fn tx ->
        :ok = Store.lock(tx, {:order, id})

        case Store.get(tx, {:order, id}) do
          nil -> {:error, :not_found}
          order -> paid(tx, order, payment)
        end
      end)

    with {:ok, {order, refund}} <- result do
      if refund, do: start_refund(opts[:provider], order, refund)
      {:ok, order}
    end
  end

  defp paid(tx, %Order{} = order, %{ref: ref} = payment) do
    key = "paid:" <> ref

    cond do
      key in order.keys or not settles?(order, payment) ->
        {:ok, {order, nil}}

      order.state == :awaiting_payment ->
        to = paid_state(order)
        :ok = confirm(order.lines, order.id, tx)
        :ok = count_promo(tx, order)
        {:ok, ^to} = State.next(order.state, to)
        save(tx, %{order | state: to, paid: payment.amount, keys: [key | order.keys]})

      order.state == :released ->
        late(tx, order, payment, key)

      true ->
        {:ok, {order, nil}}
    end
  end

  defp late(tx, order, payment, key) do
    to = paid_state(order)
    held? = hold_again(tx, order)
    {:ok, state} = State.next(:released, {:late_paid, held?, to})

    if state == :released do
      refund = %{
        ref: payment.ref,
        amount: payment.amount,
        currency: payment.currency,
        key: "refund:" <> payment.ref
      }

      order = %{order | refund: order.refund || refund, keys: [key | order.keys]}
      :ok = Store.put(tx, {:order, order.id}, order)
      {:ok, {order, if(order.refund == refund, do: refund)}}
    else
      :ok = confirm(order.lines, order.id, tx)
      :ok = count_promo(tx, order)
      save(tx, %{order | state: state, paid: payment.amount, keys: [key | order.keys]})
    end
  end

  defp hold_again(tx, order) do
    with :ok <- hold(order.lines, order.id, tx),
         :ok <- promo_again(tx, order) do
      true
    else
      {:error, :promo} ->
        :ok = release(order.lines, order.id, tx)
        false

      {:error, _reason} ->
        false
    end
  end

  defp promo_again(_tx, %Order{promo: nil}), do: :ok

  defp promo_again(tx, order) do
    case Promo.hold(
           tx,
           order.promo,
           order.id,
           order.buyer,
           order.totals.subtotal,
           order.placed_at
         ) do
      {:ok, _promo} -> :ok
      {:error, _reason} -> {:error, :promo}
    end
  end

  defp count_promo(_tx, %Order{promo: nil}), do: :ok
  defp count_promo(tx, order), do: Promo.count(tx, order.promo, order.id)

  defp paid_state(%Order{mode: :full}), do: :paid
  defp paid_state(%Order{mode: {:deposit, _amount}}), do: :deposit_paid

  defp settles?(order, %{status: status, amount: amount, currency: currency}) do
    status == :succeeded and amount == order.due and
      PaymentProviders.Money.normalize(currency) == order.totals.currency
  end

  defp start_refund(nil, order, _refund),
    do: Logger.error("order #{order.id}: a late payment needs a refund and no provider was given")

  defp start_refund(provider, order, refund) do
    case provider.refund(
           refund.ref,
           %{amount: refund.amount, currency: refund.currency},
           refund.key
         ) do
      {:ok, _ref} ->
        :ok

      other ->
        Logger.error("order #{order.id}: the refund of #{refund.ref} answered #{inspect(other)}")
    end
  end

  @doc "Releases every placed or awaiting order whose hold time has passed at `now`."
  @spec release_due(Store.t(), DateTime.t()) :: [Order.t()]
  def release_due(store, now \\ DateTime.utc_now()) do
    for {{:order, id}, %Order{state: state, hold_until: until}} <- Store.list(store, :order),
        state in [:placed, :awaiting_payment],
        DateTime.compare(until, now) != :gt,
        {:ok, %Order{state: :released} = order} <- [transition(store, id, :timeout, now)],
        do: order
  end

  @doc """
  Fulfils a paid, deposit-paid or confirmed order; what was not paid online
  is recorded as received.
  """
  @spec fulfil(Store.t(), String.t()) :: {:ok, Order.t()} | {:error, term()}
  def fulfil(store, id) do
    Store.transaction(store, fn tx ->
      :ok = Store.lock(tx, {:order, id})

      with %Order{} = order <- Store.get(tx, {:order, id}) || {:error, :not_found},
           {:ok, state} <- State.next(order.state, :fulfil) do
        if order.mode == :on_receipt do
          :ok = confirm(order.lines, order.id, tx)
          :ok = count_promo(tx, order)
        end

        order = %{order | state: state, received: order.totals.total - order.paid}
        {:ok, {order, nil}} = save(tx, order)
        {:ok, order}
      end
    end)
  end

  @doc "Refunds a paid, deposit-paid or fulfilled order whole; its download links stop."
  @spec refund(Store.t(), String.t()) :: {:ok, Order.t()} | {:error, term()}
  def refund(store, id), do: transition(store, id, :refund)

  @doc "Cancels an order not yet paid, giving back what it holds."
  @spec cancel(Store.t(), String.t()) :: {:ok, Order.t()} | {:error, term()}
  def cancel(store, id), do: transition(store, id, :cancel)

  defp transition(store, id, event, now \\ nil) do
    Store.transaction(store, fn tx ->
      :ok = Store.lock(tx, {:order, id})

      with %Order{} = order <- Store.get(tx, {:order, id}) || {:error, :not_found},
           :ok <- due?(order, event, now),
           {:ok, state} <- State.next(order.state, event) do
        if state == :released, do: :ok = release_all(order, tx)
        {:ok, {order, nil}} = save(tx, %{order | state: state})
        {:ok, %{order | state: state}}
      end
    end)
  end

  defp due?(_order, _event, nil), do: :ok

  defp due?(%Order{hold_until: until}, :timeout, now),
    do: if(DateTime.compare(until, now) == :gt, do: {:error, :not_due}, else: :ok)

  defp save(tx, order) do
    :ok = Store.put(tx, {:order, order.id}, order)
    {:ok, {order, nil}}
  end

  defp price(requests, store) do
    Enum.reduce_while(requests, {:ok, []}, fn request, {:ok, lines} ->
      case Line.from_source(request, store: store) do
        {:ok, line} -> {:cont, {:ok, [line | lines]}}
        {:error, reason} -> {:halt, {:error, {reason, request.ref}}}
      end
    end)
    |> case do
      {:ok, lines} -> {:ok, Enum.reverse(lines)}
      error -> error
    end
  end

  defp hold(lines, order_id, tx) do
    Enum.reduce_while(lines, [], fn line, held ->
      case line.source.hold(line.ref, line.quantity, order_id, tx) do
        :ok -> {:cont, [line | held]}
        {:error, reason} -> {:halt, {:error, {reason, line.ref}, held}}
      end
    end)
    |> case do
      {:error, reason, held} ->
        :ok = release(held, order_id, tx)
        {:error, reason}

      _held ->
        :ok
    end
  end

  defp confirm(lines, order_id, tx) do
    Enum.each(lines, &(:ok = &1.source.confirm(&1.ref, &1.quantity, order_id, tx)))
  end

  defp release_all(order, tx) do
    :ok = release(order.lines, order.id, tx)
    if order.promo, do: Promo.release(tx, order.promo, order.id), else: :ok
  end

  defp release(lines, order_id, tx) do
    Enum.each(lines, &(:ok = &1.source.release(&1.ref, &1.quantity, order_id, tx)))
  end

  defp new_id, do: 12 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)
end
