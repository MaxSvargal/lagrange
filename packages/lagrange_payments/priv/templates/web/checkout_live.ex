defmodule MyAppWeb.CheckoutLive do
  use MyAppWeb, :live_view

  alias MyApp.Payments

  @impl true
  def mount(_params, session, socket) do
    lines = Payments.lines(session)
    currency = lines |> List.first(%{}) |> Map.get(:currency, "usd")
    offered = Payments.offered(currency)

    {:ok,
     assign(socket,
       lines: lines,
       currency: currency,
       mixed_currency: Payments.mixed_currency?(lines),
       mode: Payments.mode(currency),
       providers: Enum.map(offered, &%{id: &1.id(), name: &1.name()}),
       email: PaymentProviders.Provider.asks_email?(offered),
       token: Base.url_encode64(:crypto.strong_rand_bytes(18), padding: false)
     )}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <main class="checkout">
      <h1>Checkout</h1>
      <p :if={Phoenix.Flash.get(@flash, :error)} role="alert">
        {Phoenix.Flash.get(@flash, :error)}
      </p>
      <MyAppWeb.Checkout.notice mode={@mode} />
      <p :if={@mixed_currency} class="checkout-mixed-currency" role="alert">
        Your cart holds prices in more than one currency, and one payment takes only one.
        Remove the items in one currency to pay for the rest.
      </p>
      <MyAppWeb.Checkout.lines lines={@lines} currency={@currency} total={not @mixed_currency} />
      <MyAppWeb.Checkout.pay_button
        :if={not @mixed_currency}
        mode={@mode}
        lines={@lines}
        providers={@providers}
        token={@token}
        email={@email}
      />
    </main>
    """
  end
end
