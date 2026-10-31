defmodule LagrangeWeb.WebhookController do
  @moduledoc """
  An inbound source's webhook (`webhooks/FR-004`). Verifies and stores the
  event once, then acknowledges; its handler runs after the response. An
  unknown source is 404, one without its secret 401, an unverified one 400, a storage failure 500 so the
  source retries.
  """
  use LagrangeWeb, :controller

  require Logger

  @doc false
  def receive(conn, %{"source" => source}) do
    case Lagrange.Webhooks.Inbound.receive(
           source,
           LagrangeWeb.Plugs.RawBody.raw(conn),
           conn.req_headers
         ) do
      {:ok, _accepted_or_duplicate} ->
        json(conn, %{received: true})

      {:error, :not_found} ->
        send_resp(conn, 404, "")

      {:error, :unauthorized} ->
        send_resp(conn, 401, "")

      {:error, :unverified} ->
        send_resp(conn, 400, "")

      {:error, reason} ->
        Logger.error("inbound webhook for #{source} not stored: #{inspect(reason)}")
        send_resp(conn, 500, "")
    end
  end
end
