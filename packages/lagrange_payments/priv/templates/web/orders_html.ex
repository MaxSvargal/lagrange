defmodule MyAppWeb.OrdersHTML do
  use MyAppWeb, :html

  def index(assigns) do
    ~H"""
    <main>
      <h1>Orders</h1>
      <p :if={Phoenix.Flash.get(@flash, :info)} role="status">{Phoenix.Flash.get(@flash, :info)}</p>
      <p :if={Phoenix.Flash.get(@flash, :error)} role="alert">{Phoenix.Flash.get(@flash, :error)}</p>
      <p :if={@orders == []} class="orders-empty">No order yet.</p>
      <table :if={@orders != []} class="orders">
        <thead>
          <tr><th>Placed</th><th>Items</th><th>Total</th><th>Paid with</th><th>State</th><th>Refunds</th></tr>
        </thead>
        <tbody>
          <tr :for={order <- @orders} data-state={order.state}>
            <td>{Calendar.strftime(order.inserted_at, "%Y-%m-%d %H:%M")}</td>
            <td>{Enum.map_join(order.lines, ", ", &"#{&1.name} × #{&1.quantity}")}</td>
            <td>{MyAppWeb.Checkout.price(order.total_cents, order.currency)}</td>
            <td class="provider">{order.provider}</td>
            <td class="state">{order.state}</td>
            <td>
              <span :if={order.refunded_cents > 0} class="refunded">
                Refunded {MyAppWeb.Checkout.price(order.refunded_cents, order.currency)}
              </span>
              <form
                :if={order.state == :paid and order.refunded_cents < order.total_cents}
                action={"/owner/orders/#{order.id}/refund"}
                method="post"
                class="refund"
              >
                <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
                <input type="hidden" name="n" value={order.refund_count} />
                <input
                  type="text"
                  name="amount"
                  inputmode="decimal"
                  aria-label="Amount to refund"
                  placeholder={MyAppWeb.Checkout.price(order.total_cents - order.refunded_cents, order.currency)}
                />
                <button type="submit">Refund</button>
              </form>
            </td>
          </tr>
        </tbody>
      </table>
    </main>
    """
  end
end
