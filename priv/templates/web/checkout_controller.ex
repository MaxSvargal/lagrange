defmodule MyAppWeb.CheckoutController do
  @moduledoc """
  Sends the shopper to the payment page of the provider they chose for
  the lines their session holds. The order is placed `:pending` first,
  so its id names the payment.
  """

  use MyAppWeb, :controller

  require Logger

  alias MyApp.Payments

  def create(conn, params) do
    with {:ok, order} <-
           Payments.place(Payments.lines(get_session(conn)),
             token: params["checkout"],
             email: params["email"]
           ),
         {:ok, provider} <- chosen(order, params["provider"]),
         {:ok, url} <- Payments.pay(order, provider, return_url(conn, order)) do
      redirect(conn, external: url)
    else
      {:done, order} ->
        redirect(conn, to: "/order-confirmation?order=" <> order.id)

      {:error, reason} when reason in [:empty, :mixed_currency] ->
        redirect(conn, to: "/checkout")

      {:error, :not_set_up} ->
        conn
        |> put_flash(:error, "Payments are not set up yet. Your order is kept.")
        |> redirect(to: "/checkout")

      {:error, :unavailable} ->
        conn
        |> put_flash(:error, "That way to pay is not available. Please choose another.")
        |> redirect(to: "/checkout")

      {:error, :amount_not_accepted} ->
        conn
        |> put_flash(
          :error,
          "This order cannot be paid this way. Please choose another way to pay."
        )
        |> redirect(to: "/checkout")

      {:error, reason} ->
        Logger.warning("checkout could not open a payment: #{inspect(reason)}")

        conn
        |> put_flash(:error, "The payment page could not be opened. Please try again.")
        |> redirect(to: "/checkout")
    end
  end

  defp chosen(%{total_cents: 0}, _id), do: {:ok, nil}

  defp chosen(order, id) do
    case {Payments.offered(order.currency), id} do
      {[], _id} ->
        {:error, :not_set_up}

      {[first | _], blank} when blank in [nil, ""] ->
        {:ok, first}

      {offered, id} ->
        case Enum.find(offered, &(&1.id() == id)) do
          nil -> {:error, :unavailable}
          provider -> {:ok, provider}
        end
    end
  end

  defp return_url(conn, order), do: origin(conn) <> "/order-confirmation?order=" <> order.id

  defp origin(conn) do
    scheme = forwarded(conn, "x-forwarded-proto") || Atom.to_string(conn.scheme)

    case forwarded(conn, "x-forwarded-host") do
      nil -> "#{scheme}://#{conn.host}#{port(scheme, conn.port)}"
      host -> "#{scheme}://#{host}"
    end
  end

  defp forwarded(conn, header) do
    case get_req_header(conn, header) do
      [value | _] -> value |> String.split(",") |> hd() |> String.trim()
      [] -> nil
    end
  end

  defp port("http", 80), do: ""
  defp port("https", 443), do: ""
  defp port(_scheme, port), do: ":#{port}"
end
