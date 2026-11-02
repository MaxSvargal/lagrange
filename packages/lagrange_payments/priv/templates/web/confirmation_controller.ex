defmodule MyAppWeb.OrderConfirmationController do
  @moduledoc "Where a provider returns the shopper: asks the provider whether the order is paid, then says so."

  use MyAppWeb, :controller

  alias MyApp.Payments

  def show(conn, %{"order" => id}) when is_binary(id),
    do: answer(conn, Payments.confirm_order(id))

  def show(conn, %{"session_id" => session_id}) when is_binary(session_id),
    do: answer(conn, Payments.confirm_session(session_id))

  def show(conn, _params), do: answer(conn, {:unpaid, nil})

  defp answer(conn, {status, order}) do
    conn =
      if status == :paid,
        do: conn |> delete_session(:cart) |> delete_session(:checkout_lines),
        else: conn

    mode = Payments.mode(if(order, do: order.currency, else: "usd"))
    render(conn, :show, status: status, order: order, mode: mode)
  end
end
