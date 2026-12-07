defmodule MyApp.Payments do
  @moduledoc """
  What the checkout charges and how an order becomes paid. Lines come
  from the visitor's session, which the server signs: the cart when
  there is one, or `:checkout_lines` a page of this application put
  there. Prices are never read from what the browser posts. An order
  is paid only through `PaymentProviders.Notification`, from the payment
  its provider reports.
  """

  require Logger

  alias PaymentProviders.Providers.Fake, as: Clock
  alias PaymentProviders.Notification
  alias PaymentProviders.Provider

  @first_check 60
  @max_gap 3600
  @window 25 * 3600

  @type line :: %{
          name: String.t(),
          unit_cents: non_neg_integer(),
          quantity: pos_integer(),
          currency: String.t()
        }

  @doc "The providers a checkout in `currency` offers, in order."
  def offered(currency), do: Provider.offered(currency)

  @doc "Whether a checkout in `currency` takes payment: `:not_set_up`, `:test` or `:live`."
  def mode(currency \\ "usd"), do: Provider.mode(currency)

  @doc "The lines the visitor's session holds."
  @spec lines(map()) :: [line()]
  # template: if cart?
  def lines(session) do
    case cart_lines(session["cart"]) do
      [] -> given_lines(session["checkout_lines"])
      lines -> lines
    end
  end

  defp cart_lines(cart) when is_map(cart) and map_size(cart) > 0 do
    for %{product: product, quantity: quantity} <- MyApp.Cart.lines(cart) do
      %{
        name: product.name,
        unit_cents: product.price_cents,
        quantity: quantity,
        currency: product.currency
      }
    end
  end

  defp cart_lines(_none), do: []
  # template: else
  def lines(session), do: given_lines(session["checkout_lines"])
  # template: end

  @doc "What `lines` cost together, in the smallest unit of their currency."
  def total_cents(lines), do: lines |> Enum.map(&(&1.unit_cents * &1.quantity)) |> Enum.sum()

  @doc "Whether `lines` are priced in more than one currency, which one payment cannot take."
  def mixed_currency?(lines),
    do: lines |> Enum.uniq_by(&String.downcase(&1.currency)) |> length() > 1

  @doc """
  The pending order for `lines`, all priced in one currency. A checkout
  form `opts[:token]` submitted again finds the order it placed.
  """
  def place(lines, opts \\ [])
  def place([], _opts), do: {:error, :empty}

  def place([first | _] = lines, opts) do
    if mixed_currency?(lines) do
      {:error, :mixed_currency}
    else
      attrs = %{
        lines: Enum.map(lines, &Map.take(&1, [:name, :unit_cents, :quantity])),
        total_cents: total_cents(lines),
        currency: first.currency,
        email: present(opts[:email]),
        checkout_token: present(opts[:token])
      }

      case placed(attrs) do
        {:ok, order} -> {:ok, order}
        :changed -> create(%{attrs | checkout_token: nil})
        :none -> create(attrs)
      end
    end
  end

  defp placed(%{checkout_token: nil}), do: :none

  defp placed(%{checkout_token: token} = attrs) do
    case MyApp.Content.get_order_by_checkout(token) do
      {:ok, order} -> if same?(order, attrs), do: {:ok, order}, else: :changed
      {:error, _none} -> :none
    end
  end

  defp same?(order, attrs) do
    order.total_cents == attrs.total_cents and
      String.downcase(order.currency) == String.downcase(attrs.currency) and
      Enum.map(order.lines, &Map.take(&1, [:name, :unit_cents, :quantity])) == attrs.lines
  end

  defp create(attrs) do
    case MyApp.Content.place_order(attrs) do
      {:ok, order} ->
        {:ok, order}

      {:error, reason} ->
        case placed(attrs) do
          {:ok, order} -> {:ok, order}
          _none -> {:error, reason}
        end
    end
  end

  @doc """
  Sends `order` to `provider` for payment: `{:ok, url}` is where the
  visitor pays, and `{:done, order}` means there is nothing left to pay
  there. A submit repeated for the same provider resumes the payment it
  opened; a canceled payment or another provider opens a new attempt.
  """
  def pay(%{state: :paid} = order, _provider, _return_url), do: {:done, order}

  def pay(%{total_cents: 0} = order, _provider, _return_url) do
    with {:ok, order} <- MyApp.Content.mark_order_paid(order, "none", "none"), do: {:done, order}
  end

  def pay(order, provider, return_url) do
    if order.provider == provider.id() and is_binary(order.payment_url),
      do: resume(order, provider, return_url),
      else: start(order, provider, return_url, attempt(order))
  end

  defp resume(order, provider, return_url) do
    case provider.payment(order.provider_ref) do
      {:ok, %{status: :canceled}} ->
        start(order, provider, return_url, order.attempt + 1)

      {:ok, %{status: :succeeded}} ->
        Notification.confirm(provider, order.provider_ref, orders())
        {:done, order}

      _pending_or_unreachable ->
        {:ok, order.payment_url}
    end
  end

  defp attempt(%{provider_ref: nil} = order), do: order.attempt
  defp attempt(order), do: order.attempt + 1

  defp start(order, provider, return_url, attempt) do
    payment = %{
      id: order.id,
      attempt: attempt,
      currency: order.currency,
      total_cents: order.total_cents,
      email: order.email,
      lines: Enum.map(order.lines, &Map.take(&1, [:name, :unit_cents, :quantity]))
    }

    now = Clock.now()

    with {:ok, %{ref: ref, redirect: url}} <-
           provider.start(payment, return_url, Provider.key(payment)),
         {:ok, _order} <-
           MyApp.Content.start_order_payment(order, %{
             provider: provider.id(),
             provider_ref: ref,
             payment_url: url,
             attempt: attempt,
             stripe_session_id: if(provider.id() == "stripe", do: ref),
             payment_started_at: now,
             next_check_at: DateTime.add(now, @first_check, :second),
             earlier_refs: earlier_refs(order, now)
           }) do
      {:ok, url}
    end
  end

  defp earlier_refs(%{provider_ref: nil} = order, now), do: live(order.earlier_refs, now)

  defp earlier_refs(order, now) do
    replaced = %{
      "provider" => order.provider,
      "ref" => order.provider_ref,
      "started_at" => DateTime.to_iso8601(order.payment_started_at || order.inserted_at)
    }

    live([replaced | order.earlier_refs], now)
  end

  defp live(refs, now), do: Enum.filter(refs, &(DateTime.diff(now, started_at(&1)) <= @window))

  defp started_at(%{"started_at" => %DateTime{} = at}), do: at

  defp started_at(%{"started_at" => at}) do
    {:ok, at, _offset} = DateTime.from_iso8601(at)
    at
  end

  @doc """
  Asks again about every order whose check is due:
  each payment it started that has not settled, then its pending
  refunds, and schedules its next check. One order's failure is logged
  and never stops the others.
  """
  def reconfirm_due(now \\ Clock.now()) do
    for order <- MyApp.Content.list_unsettled_orders!(now) do
      try do
        reconfirm(order, now)
      rescue
        error ->
          Logger.error("order #{order.id} could not be checked: #{Exception.message(error)}")
      end
    end

    :ok
  end

  defp reconfirm(order, now) do
    open = order |> refs() |> live(now) |> Enum.filter(&(asked(order, &1) == :open))
    waiting? = refunds_waiting?(order)

    MyApp.Content.schedule_order_check(order, %{
      next_check_at: next_check(order, open, waiting?, now),
      earlier_refs: Enum.reject(open, &(&1["ref"] == order.provider_ref))
    })
  end

  defp refs(%{state: :pending, provider_ref: ref} = order) when is_binary(ref) do
    current = %{
      "provider" => order.provider,
      "ref" => ref,
      "started_at" => order.payment_started_at || order.inserted_at
    }

    [current | order.earlier_refs]
  end

  defp refs(order), do: order.earlier_refs

  defp asked(order, %{"provider" => id, "ref" => ref}) do
    with {:ok, provider} <- Provider.fetch(id),
         true <- provider.configured?() do
      case provider.payment(ref) do
        {:ok, %{status: :succeeded}} ->
          case Notification.confirm(provider, ref, orders()) do
            {:ok, _outcome} -> :done
            {:error, _unreachable} -> :open
          end

        {:ok, %{status: :canceled}} ->
          :done

        _pending_or_unreachable ->
          :open
      end
    else
      _not_configured ->
        Logger.warning(
          "order #{order.id}: #{id} is not configured, so its payment cannot be confirmed"
        )

        :open
    end
  end

  defp refunds_waiting?(order) do
    pending = order.refunds |> Enum.filter(&(&1.state == :pending)) |> Enum.sort_by(& &1.n)

    case {pending, Provider.fetch(order.provider)} do
      {[], _provider} ->
        false

      {pending, {:ok, provider}} ->
        pending
        |> Enum.map(&settle_refund(provider, order, &1))
        |> Enum.any?(&(not match?({:ok, %{state: state}} when state != :pending, &1)))

      {_pending, :error} ->
        true
    end
  end

  defp next_check(order, open, waiting?, now) do
    gap =
      order.payment_started_at
      |> Kernel.||(now)
      |> then(&DateTime.diff(now, &1))
      |> max(@first_check)
      |> min(@max_gap)

    payment =
      case open do
        [] ->
          nil

        open ->
          ends =
            open
            |> Enum.map(&DateTime.add(started_at(&1), @window, :second))
            |> Enum.max(DateTime)

          if DateTime.compare(now, ends) == :lt,
            do: Enum.min([DateTime.add(now, gap, :second), ends], DateTime)
      end

    refund = if waiting?, do: DateTime.add(now, gap, :second)

    case Enum.reject([payment, refund], &is_nil/1) do
      [] -> nil
      times -> Enum.min(times, DateTime)
    end
  end

  @doc """
  Asks the provider of order `id` whether it is paid: `{:paid | :confirming
  | :unpaid, order}`. `:confirming` is a payment that a provider sending
  no notifications still reports started, which may be paid already.
  """
  def confirm_order(id) do
    case get(id) do
      {:ok, order} ->
        order = confirm(order)
        {status(order), order}

      :error ->
        {:unpaid, nil}
    end
  end

  @doc "Asks Stripe whether the order of Checkout Session `session_id` is paid."
  def confirm_session(session_id) do
    case MyApp.Content.get_order_by_session(session_id) do
      {:ok, order} -> confirm_order(order.id)
      {:error, _not_found} -> {:unpaid, nil}
    end
  end

  defp confirm(%{state: :pending, provider: id, provider_ref: ref} = order)
       when is_binary(ref) do
    with {:ok, provider} <- Provider.fetch(id),
         {:ok, _outcome} <- Notification.confirm(provider, ref, orders()),
         {:ok, order} <- get(order.id) do
      order
    else
      {:error, reason} ->
        Logger.warning("order #{order.id} could not be confirmed: #{inspect(reason)}")
        order

      _unknown ->
        order
    end
  end

  defp confirm(order), do: order

  defp status(%{state: :paid}), do: :paid

  defp status(%{provider: id, provider_ref: ref}) when is_binary(ref) do
    with {:ok, provider} <- Provider.fetch(id),
         false <- Provider.notifies?(provider),
         {:ok, %{status: status}} when status in [:pending, :waiting_for_capture] <-
           provider.payment(ref) do
      :confirming
    else
      _unpaid -> :unpaid
    end
  end

  defp status(_order), do: :unpaid

  @doc """
  Refunds `amount` (in the currency's major unit) of paid order `id` as
  its refund number `n`, the count of refunds the owner's form saw. The
  same `n` sent again is the same refund, so the provider is asked
  once; a refund is never more than what is left of the order.
  """
  def refund(id, amount, n) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         {:ok, order} <- MyApp.Content.get_order(id, load: [:refunded_cents, :refund_count]),
         :paid <- order.state,
         {:ok, provider} <- Provider.fetch(order.provider),
         {n, ""} <- Integer.parse(to_string(n)),
         {:ok, refund} <- numbered(order, n, amount) do
      case settle_refund(provider, order, refund) do
        {:error, reason} = error ->
          unless refused?(reason), do: check_soon(order)
          error

        settled ->
          settled
      end
    else
      {:error, reason} -> {:error, reason}
      _invalid -> {:error, :not_refundable}
    end
  end

  defp numbered(order, n, amount) do
    case MyApp.Content.get_refund(order.id, n) do
      {:ok, refund} ->
        {:ok, refund}

      {:error, _none} when n != order.refund_count ->
        {:error, :stale}

      {:error, _none} ->
        with {:ok, cents} <- refundable(order, amount) do
          attrs = %{order_id: order.id, n: n, amount_cents: cents, currency: order.currency}

          case MyApp.Content.request_refund(attrs) do
            {:ok, refund} ->
              {:ok, refund}

            {:error, reason} ->
              case MyApp.Content.get_refund(order.id, n) do
                {:ok, refund} -> {:ok, refund}
                {:error, _none} -> {:error, reason}
              end
          end
        end
    end
  end

  defp check_soon(order) do
    soon = DateTime.add(Clock.now(), @first_check, :second)

    if is_nil(order.next_check_at) or DateTime.compare(order.next_check_at, soon) == :gt,
      do: MyApp.Content.schedule_order_check(order, %{next_check_at: soon})
  end

  defp refundable(order, amount) do
    amount = amount |> to_string() |> String.trim() |> String.replace(",", ".")

    case PaymentProviders.Money.from_decimal_string(amount, order.currency) do
      {:ok, cents} when cents > 0 and cents <= order.total_cents - order.refunded_cents ->
        {:ok, cents}

      _beyond ->
        {:error, :amount}
    end
  end

  @doc "Asks the providers about every refund still pending."
  def refresh_refunds do
    for refund <- MyApp.Content.list_pending_refunds!(),
        {:ok, provider} <- [Provider.fetch(refund.order.provider)] do
      settle_refund(provider, refund.order, refund)
    end

    :ok
  end

  defp settle_refund(_provider, _order, %{state: state} = refund) when state != :pending,
    do: {:ok, refund}

  defp settle_refund(provider, order, %{provider_ref: nil} = refund) do
    {:ok, %{refunds: refunds}} = MyApp.Content.get_order(order.id, load: [:refunds])
    earlier = Enum.filter(refunds, &(&1.n < refund.n and &1.state != :canceled))

    if Enum.any?(earlier, &is_nil(&1.provider_ref)),
      do: {:error, :earlier_refund_pending},
      else: send_refund(provider, order, refund, Enum.sum(Enum.map(earlier, & &1.amount_cents)))
  end

  defp settle_refund(provider, _order, refund),
    do: settle_refund(provider, nil, refund, refund.provider_ref)

  defp send_refund(provider, order, refund, refunded) do
    money = %{amount: refund.amount_cents, currency: order.currency, refunded: refunded}

    case provider.refund(order.provider_ref, money, Provider.refund_key(order, refund.n)) do
      {:ok, ref} ->
        settle_refund(provider, order, refund, ref)

      {:error, reason} ->
        Logger.warning("refund #{refund.n} of order #{order.id} was not made: #{inspect(reason)}")
        if refused?(reason), do: MyApp.Content.record_refund(refund, %{state: :canceled})
        {:error, reason}
    end
  end

  defp settle_refund(provider, _order, refund, ref) do
    state =
      case provider.refund_status(ref) do
        {:ok, state} -> state
        {:error, _unreachable} -> :pending
      end

    MyApp.Content.record_refund(refund, %{provider_ref: ref, state: state})
  end

  defp refused?({_provider, status, _body}) when status in 400..499 and status not in [409, 429],
    do: true

  defp refused?(:not_paid), do: true
  defp refused?(_unreachable), do: false

  @doc "Handles provider `id`'s notification request: `{http_status, outcome}`."
  def notify(id, conn) do
    case Provider.fetch(id) do
      {:ok, provider} -> Notification.handle(provider, conn, orders())
      :error -> {404, :unknown_provider}
    end
  end

  @doc "This application's orders, as `PaymentProviders.Notification` reads and pays them."
  def orders do
    %{
      find: fn provider, ref ->
        case MyApp.Content.get_order_by_payment(provider, ref) do
          {:ok, order} -> {:ok, order}
          {:error, _not_found} -> :error
        end
      end,
      get: &get/1,
      mark_paid: fn order, payment ->
        MyApp.Content.mark_order_paid(order, payment.provider, payment.ref)
      end
    }
  end

  defp get(id) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         {:ok, order} <- MyApp.Content.get_order(id) do
      {:ok, order}
    else
      _not_found -> :error
    end
  end

  defp present(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      value -> value
    end
  end

  defp present(_none), do: nil

  defp given_lines(lines) when is_list(lines), do: Enum.flat_map(lines, &given_line/1)
  defp given_lines(_none), do: []

  defp given_line(%{} = line) do
    line = Map.new(line, fn {key, value} -> {to_string(key), value} end)

    with %{"name" => name, "unit_cents" => cents, "quantity" => quantity}
         when is_binary(name) and is_integer(cents) and cents >= 0 and is_integer(quantity) and
                quantity > 0 <- line do
      [%{name: name, unit_cents: cents, quantity: quantity, currency: line["currency"] || "usd"}]
    else
      _malformed -> []
    end
  end

  defp given_line(_malformed), do: []
end
