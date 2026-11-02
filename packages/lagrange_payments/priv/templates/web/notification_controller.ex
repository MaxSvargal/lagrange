defmodule MyAppWeb.PaymentNotificationController do
  @moduledoc """
  A payment provider's notifications. A notification only names a
  payment: the order is paid once the provider, asked again, says that
  payment succeeded for its total. One that does not verify changes
  nothing.
  """

  use MyAppWeb, :controller

  alias MyApp.Payments

  def create(conn, %{"provider" => provider}) do
    {status, _outcome} = Payments.notify(provider, conn)
    send_resp(conn, status, "")
  end

  def stripe(conn, params), do: create(conn, Map.put(params, "provider", "stripe"))
end
