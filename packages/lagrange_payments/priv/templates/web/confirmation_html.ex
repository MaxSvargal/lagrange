defmodule MyAppWeb.OrderConfirmationHTML do
  use MyAppWeb, :html

  def show(assigns) do
    ~H"""
    <main class="order-confirmation">
      <meta :if={@status == :confirming} http-equiv="refresh" content="10" />
      <h1>Your order</h1>
      <MyAppWeb.Checkout.notice mode={@mode} />
      <MyAppWeb.Checkout.order_status status={@status} order={@order} />
    </main>
    """
  end
end
