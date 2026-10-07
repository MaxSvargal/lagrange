defmodule AxonnPayments.BodyReader do
  @moduledoc """
  A `Plug.Parsers` body reader that keeps the raw body in
  `conn.assigns.raw_body` for the webhook path only, so
  `AxonnPayments.Webhook.verify/4` sees the bytes Stripe signed.

      plug Plug.Parsers,
        parsers: [:urlencoded, :multipart, :json],
        body_reader: {AxonnPayments.BodyReader, :read_body, ["/webhooks/stripe"]},
        json_decoder: Jason
  """

  @doc "Reads the body as `Plug.Conn.read_body/2` does, keeping it on `path`."
  @spec read_body(Plug.Conn.t(), keyword(), String.t()) ::
          {:ok, binary(), Plug.Conn.t()} | {:more, binary(), Plug.Conn.t()} | {:error, term()}
  def read_body(conn, opts, path) do
    if conn.path_info == String.split(path, "/", trim: true) do
      case Plug.Conn.read_body(conn, opts) do
        {:ok, body, conn} -> {:ok, body, keep(conn, body)}
        {:more, body, conn} -> {:more, body, keep(conn, body)}
        other -> other
      end
    else
      Plug.Conn.read_body(conn, opts)
    end
  end

  defp keep(conn, body),
    do: Plug.Conn.assign(conn, :raw_body, (conn.assigns[:raw_body] || "") <> body)
end
