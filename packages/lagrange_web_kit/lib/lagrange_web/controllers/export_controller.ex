defmodule LagrangeWeb.ExportController do
  @moduledoc """
  `GET /exports/:token`, the link an organization's export mails
  (`tenancy/FR-031`, `platform/FR-094`). A signed-out visitor is sent to sign
  in and brought back, so only an address it was mailed to or a member is
  redirected to the archive, and anyone else is told it is not for them.
  """
  @moduledoc tier: :public
  use LagrangeWeb, :controller

  require Logger

  @doc false
  def show(conn, %{"token" => token}) do
    conn =
      conn
      |> put_resp_header("referrer-policy", "no-referrer")
      |> put_resp_header("cache-control", "no-store")

    case Lagrange.Tenancy.download_export(token, actor: conn.assigns[:current_user], ip: ip(conn)) do
      {:ok, url} ->
        redirect(conn, external: url)

      {:error, :signed_out} ->
        conn
        |> put_session(:return_to, "/exports/#{URI.encode(token)}")
        |> redirect(to: LagrangeWeb.Auth.Door.path(conn, "sign-in"))

      {:error, reason} when reason in [:not_found, :expired] ->
        unavailable(conn, :gone, :expired)

      {:error, :refused} ->
        unavailable(conn, :forbidden, :refused)

      {:error, reason} ->
        Logger.error("export download failed: #{inspect(reason)}")
        unavailable(conn, :service_unavailable, :failed)
    end
  end

  defp unavailable(conn, status, reason) do
    conn |> put_status(status) |> render(:unavailable, reason: reason)
  end

  defp ip(conn), do: conn.remote_ip |> :inet.ntoa() |> to_string()
end
