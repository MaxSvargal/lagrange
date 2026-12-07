defmodule MyAppWeb.Checkout do
  @moduledoc "The checkout's parts: the payment notice, the lines, the pay buttons and an order's status."

  use MyAppWeb, :html

  @symbols %{"usd" => "$", "eur" => "€", "gbp" => "£"}

  @doc ~S'A price in the smallest unit of `currency`, as a shopper reads it: `"$129.50"`.'
  def price(cents, currency) do
    amount = PaymentProviders.Money.to_decimal_string(cents, currency)

    case Map.fetch(@symbols, String.downcase(to_string(currency))) do
      {:ok, symbol} -> symbol <> amount
      :error -> String.upcase(to_string(currency)) <> " " <> amount
    end
  end

  @doc "Says whether a payment here is real."
  attr(:mode, :atom, required: true)

  def notice(assigns) do
    ~H"""
    <p :if={@mode == :test} class="payment-notice test-mode" role="note">
      Test mode: no real payment is taken.
    </p>
    <p :if={@mode == :not_set_up} class="payment-notice not-set-up" role="note">
      Payments are not set up yet. Your order is kept.
    </p>
    """
  end

  @doc "Lines with their prices and, unless `total` is false, the total."
  attr(:lines, :list, required: true)
  attr(:currency, :string, default: "usd")
  attr(:total, :boolean, default: true)

  def lines(assigns) do
    ~H"""
    <p :if={@lines == []} class="checkout-empty">There is nothing to pay for.</p>
    <div :if={@lines != []} class="checkout-lines">
      <ul>
        <li :for={line <- @lines}>
          <span class="name">{line.name}</span>
          <span class="quantity">× {line.quantity}</span>
          <span class="price">{price(line.unit_cents * line.quantity, Map.get(line, :currency, @currency))}</span>
        </li>
      </ul>
      <p :if={@total} class="total">
        Total <strong>{price(Enum.sum(Enum.map(@lines, &(&1.unit_cents * &1.quantity))), @currency)}</strong>
      </p>
    </div>
    """
  end

  @doc """
  The form that sends the shopper to a provider's payment page: one
  button per provider. `token` names this form, so submitting it twice
  pays one order. Left out, the providers are those offered for the
  lines' currency and the token is a fresh one.
  """
  attr(:mode, :atom, required: true)
  attr(:lines, :list, required: true)
  attr(:providers, :list, default: nil)
  attr(:token, :string, default: nil)
  attr(:email, :boolean, default: nil)

  def pay_button(assigns) do
    offered =
      assigns.lines
      |> List.first(%{})
      |> Map.get(:currency, "usd")
      |> PaymentProviders.Provider.offered()

    assigns =
      assigns
      |> assign(
        :providers,
        assigns.providers || Enum.map(offered, &%{id: &1.id(), name: &1.name()})
      )
      |> assign(
        :token,
        assigns.token || Base.url_encode64(:crypto.strong_rand_bytes(18), padding: false)
      )
      |> assign(
        :email,
        if(is_nil(assigns.email),
          do: PaymentProviders.Provider.asks_email?(offered),
          else: assigns.email
        )
      )

    ~H"""
    <form :if={@mode != :not_set_up and @lines != []} action="/checkout" method="post" class="pay">
      <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
      <input type="hidden" name="checkout" value={@token} />
      <label :if={@email} class="receipt-email">
        Email for your receipt <input type="email" name="email" autocomplete="email" />
      </label>
      <button
        :for={provider <- @providers}
        type="submit"
        name="provider"
        value={provider.id}
      >
        {if length(@providers) == 1, do: "Pay", else: "Pay with #{provider.name}"}
      </button>
    </form>
    """
  end

  @doc "What happened to an order's payment."
  attr(:status, :atom, required: true)
  attr(:order, :any, default: nil)

  def order_status(assigns) do
    ~H"""
    <div :if={@status == :paid} class="order-status paid" role="status">
      <h2>Thank you. Your order is paid.</h2>
      <.lines :if={@order} lines={@order.lines} currency={@order.currency} />
    </div>
    <div :if={@status == :confirming} class="order-status confirming" role="status">
      <h2>Your payment is being confirmed. This page updates by itself.</h2>
    </div>
    <div :if={@status not in [:paid, :confirming]} class="order-status unpaid" role="status">
      <h2>The payment did not complete.</h2>
      <p><a href="/checkout">Back to checkout</a></p>
    </div>
    """
  end
end
