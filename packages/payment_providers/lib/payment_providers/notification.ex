defmodule PaymentProviders.Notification do
  @moduledoc """
  The one path by which an order becomes paid.

  A provider's notification is only a nudge: `handle/3` asks the provider
  whether it verifies and which payment it names, then `confirm/3` fetches
  that payment and marks the order paid only when the fetched status is
  `:succeeded` and its amount and currency are the order's. The return
  page calls `confirm/3` for its own order, so a lost notification leaves
  no paid order unpaid.

  `orders` is the application's:

    * `find.(provider_id, ref)` is `{:ok, order}` for the order whose
      payment `ref` is, or `:error`; an order has `id`, `state`,
      `total_cents` and `currency`;
    * `get.(order_id)` is `{:ok, order}` for the order with that id, or
      `:error`; it finds the order a payment of an earlier attempt names;
    * `mark_paid.(order, payment)` marks it paid in one conditional
      update, so many confirmations write one `paid_at`. `payment` carries
      the `provider` id and `ref` that paid.
  """
  @moduledoc tier: :public

  require Logger

  alias PaymentProviders.Money

  @type orders :: %{
          required(:find) => (String.t(), String.t() -> {:ok, map()} | :error),
          required(:get) => (String.t() -> {:ok, map()} | :error),
          required(:mark_paid) => (map(), map() -> {:ok, term()} | :ok | {:error, term()})
        }
  @type outcome :: :paid | :unpaid | :mismatch | :ignored

  defp unparsed_body(conn) do
    case Plug.Conn.read_body(conn) do
      {:ok, body, _conn} -> body
      _unread -> ""
    end
  end

  @doc """
  Handles a provider's notification request: `{status, outcome}` or
  `{status, {:error, reason}}`, where `status` is the HTTP status to
  answer. An unverified request changes nothing and is answered with the
  provider's `refused_status/0`; a payment that cannot be fetched is
  answered 500, so the provider sends the notification again. The sender's
  address is `conn.remote_ip`, as the caller's proxy plug set it, or the
  `:remote_ip` option.
  """
  @spec handle(module(), Plug.Conn.t(), orders(), keyword()) ::
          {Plug.Conn.status(), outcome() | {:error, term()}}
  def handle(provider, %Plug.Conn{} = conn, orders, opts \\ []) do
    body = conn.assigns[:raw_body] || unparsed_body(conn)
    ip = Keyword.get(opts, :remote_ip, conn.remote_ip)

    case PaymentProviders.Provider.apply_with(
           provider,
           :notification,
           [body, conn.req_headers, ip],
           opts
         ) do
      {:ok, ref} ->
        case confirm(provider, ref, orders, opts) do
          {:ok, outcome} ->
            {200, outcome}

          {:error, reason} ->
            Logger.warning(
              "#{provider.name()} payment #{ref} could not be fetched: #{inspect(reason)}"
            )

            {500, {:error, reason}}
        end

      :ignore ->
        {200, :ignored}

      {:error, :unverified} ->
        Logger.warning(
          "a #{provider.name()} notification from #{:inet.ntoa(ip)} did not verify; nothing changed"
        )

        {provider.refused_status(), {:error, :unverified}}
    end
  end

  @doc """
  Fetches payment `ref` from `provider` with `opts` and marks its order paid
  when the payment succeeded for the order's amount and currency.
  """
  @spec confirm(module(), String.t(), orders(), keyword()) :: {:ok, outcome()} | {:error, term()}
  def confirm(provider, ref, orders, opts \\ []) when is_binary(ref) do
    case orders.find.(provider.id(), ref) do
      {:ok, order} ->
        with {:ok, payment} <- fetch(provider, ref, opts),
             do: settle(provider, order, payment, orders)

      _not_current ->
        case fetch(provider, ref, opts) do
          {:ok, payment} -> earlier_attempt(provider, payment, orders)
          {:error, _not_ours} -> {:ok, :ignored}
        end
    end
  end

  defp fetch(provider, ref, opts) do
    with {:ok, payment} <- PaymentProviders.Provider.apply_with(provider, :payment, [ref], opts),
         do: {:ok, Map.merge(payment, %{provider: provider.id(), ref: ref})}
  end

  @doc "Whether a fetched payment is for exactly the order's amount and currency."
  @spec matches?(map(), map()) :: boolean()
  def matches?(%{amount: amount, currency: currency} = payment, order)
      when is_integer(amount) and is_binary(currency) do
    amount == order.total_cents and
      Money.normalize(currency) == Money.normalize(order.currency) and
      Map.get(payment, :order_id) in [nil, to_string(order.id)]
  end

  def matches?(_payment, _order), do: false

  defp settle(provider, order, %{status: :succeeded} = payment, orders) do
    if matches?(payment, order) do
      mark(order, payment, orders)
    else
      Logger.error(
        "#{provider.name()} payment #{payment.ref} succeeded for #{inspect(payment.amount)} " <>
          "#{payment.currency} (order #{inspect(Map.get(payment, :order_id))}), but order " <>
          "#{order.id} is #{order.total_cents} #{Money.normalize(order.currency)}; " <>
          "the order is not marked paid"
      )

      {:ok, :mismatch}
    end
  end

  defp settle(_provider, _order, _payment, _orders), do: {:ok, :unpaid}

  defp earlier_attempt(provider, %{status: :succeeded, order_id: order_id} = payment, orders)
       when is_binary(order_id) do
    case orders.get.(order_id) do
      {:ok, %{state: state} = order} when state in [:paid, "paid"] ->
        also =
          if matches?(payment, order),
            do: "also paid order #{order.id}",
            else:
              "took #{inspect(payment.amount)} #{payment.currency} for order #{order.id}, not its total"

        Logger.error(
          "#{provider.name()} payment #{payment.ref} #{also}, which is paid through " <>
            "#{Map.get(order, :provider)} #{Map.get(order, :provider_ref)}; refund one of them"
        )

        {:ok, :ignored}

      {:ok, order} ->
        settle(provider, order, payment, orders)

      _not_ours ->
        {:ok, :ignored}
    end
  end

  defp earlier_attempt(_provider, _payment, _orders), do: {:ok, :ignored}

  defp mark(order, payment, orders) do
    case orders.mark_paid.(order, payment) do
      :ok -> {:ok, :paid}
      {:ok, _order} -> {:ok, :paid}
      {:error, reason} -> if stale?(reason), do: {:ok, :paid}, else: {:error, reason}
    end
  end

  defp stale?(%{errors: errors}) when is_list(errors), do: Enum.any?(errors, &stale?/1)

  defp stale?(%{__struct__: struct}) when is_atom(struct),
    do: String.ends_with?(Atom.to_string(struct), ".StaleRecord")

  defp stale?(:stale), do: true
  defp stale?(_reason), do: false
end
