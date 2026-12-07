defmodule PaymentProviders.BodyReader do
  @moduledoc """
  A `Plug.Parsers` body reader that keeps the raw body in
  `conn.assigns.raw_body` for the notification paths only, so a provider
  verifies the bytes it signed. A path is one string or a list of them,
  and a `*` segment matches any one segment.

      plug Plug.Parsers,
        parsers: [:urlencoded, :multipart, :json],
        body_reader:
          {PaymentProviders.BodyReader, :read_body, [["/webhooks/stripe", "/payments/*/webhook"]]},
        json_decoder: Jason
  """

  @doc "Reads the body as `Plug.Conn.read_body/2` does, keeping it on `paths`."
  @spec read_body(Plug.Conn.t(), keyword(), String.t() | [String.t()]) ::
          {:ok, binary(), Plug.Conn.t()} | {:more, binary(), Plug.Conn.t()} | {:error, term()}
  def read_body(conn, opts, paths) do
    if Enum.any?(List.wrap(paths), &matches?(conn.path_info, String.split(&1, "/", trim: true))) do
      case Plug.Conn.read_body(conn, opts) do
        {:ok, body, conn} -> {:ok, body, keep(conn, body)}
        {:more, body, conn} -> {:more, body, keep(conn, body)}
        other -> other
      end
    else
      Plug.Conn.read_body(conn, opts)
    end
  end

  defp matches?([], []), do: true
  defp matches?([_segment | path], ["*" | pattern]), do: matches?(path, pattern)
  defp matches?([segment | path], [segment | pattern]), do: matches?(path, pattern)
  defp matches?(_path, _pattern), do: false

  defp keep(conn, body),
    do: Plug.Conn.assign(conn, :raw_body, (conn.assigns[:raw_body] || "") <> body)
end
