defmodule LagrangeWeb.BillingNotificationController do
  @moduledoc """
  The payment provider's notification at `/billing/webhooks/:source`, mounted
  by `Lagrange.Billing.Extension.routes/0` (`billing/FR-005`, `billing/FR-022`):
  billing fetches the payment and settles what it pays, answering with the
  status its outcome calls for. Any other source is an inbound webhook.
  """
  use LagrangeWeb, :controller

  @doc false
  def receive(conn, %{"source" => source} = params) do
    if Lagrange.Billing.payments_source?(source),
      do: notified(conn),
      else: LagrangeWeb.WebhookController.receive(conn, params)
  end

  def receive(conn, _params), do: notified(conn)

  defp notified(conn) do
    {status, _outcome} = Lagrange.Billing.notification(conn)
    send_resp(conn, status, "")
  end
end
