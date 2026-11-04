defmodule LagrangeWeb.Plugs.RawBody do
  @moduledoc """
  `Plug.Parsers`' body reader, keeping the bytes a provider webhook was
  signed over, since parsing re-encodes JSON, and the bytes a v1 API
  request's idempotency fingerprint covers. The raw body is kept in
  `conn.assigns.raw_body` for those paths only.
  """
  @moduledoc tier: :public
  @webhook_prefix "/billing/webhooks/"
  @api_prefix "/api/v1/"
  @inbound_prefix "/webhooks/"

  def read_body(%Plug.Conn{request_path: @webhook_prefix <> _} = conn, opts), do: keep(conn, opts)
  def read_body(%Plug.Conn{request_path: @api_prefix <> _} = conn, opts), do: keep(conn, opts)
  def read_body(%Plug.Conn{request_path: @inbound_prefix <> _} = conn, opts), do: keep(conn, opts)
  def read_body(conn, opts), do: Plug.Conn.read_body(conn, opts)

  defp keep(conn, opts) do
    case Plug.Conn.read_body(conn, opts) do
      {status, body, conn} when status in [:ok, :more] ->
        raw = [Map.get(conn.assigns, :raw_body, "") | body] |> IO.iodata_to_binary()
        {status, body, Plug.Conn.assign(conn, :raw_body, raw)}

      other ->
        other
    end
  end

  @doc "The request body as the client sent it."
  def raw(conn), do: Map.get(conn.assigns, :raw_body, "")
end
