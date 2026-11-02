defmodule MyAppWeb.OrdersController do
  use MyAppWeb, :controller

  alias MyApp.Payments

  def index(conn, _params) do
    Payments.refresh_refunds()
    orders = MyApp.Content.list_orders!(load: [:refunded_cents, :refund_count])
    render(conn, :index, orders: orders)
  end

  def refund(conn, %{"id" => id} = params) do
    conn =
      case Payments.refund(id, params["amount"], params["n"]) do
        {:ok, _refund} ->
          put_flash(conn, :info, "The refund is on its way.")

        {:error, :amount} ->
          put_flash(conn, :error, "Enter an amount up to what is left to refund.")

        {:error, :stale} ->
          put_flash(conn, :error, "This order was refunded meanwhile. Check it and try again.")

        {:error, :earlier_refund_pending} ->
          put_flash(conn, :info, "This refund is sent once the previous one is.")

        {:error, :awaiting_settlement} ->
          put_flash(conn, :info, "The bank settles the payment first; the refund is sent then.")

        {:error, _reason} ->
          put_flash(conn, :error, "The refund could not be made. Please try again later.")
      end

    redirect(conn, to: "/owner/orders")
  end
end
