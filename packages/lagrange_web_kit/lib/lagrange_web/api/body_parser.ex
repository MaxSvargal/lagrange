defmodule LagrangeWeb.Api.BodyParser do
  @moduledoc """
  `Plug.Parsers` for the endpoint, answering a v1 API body that does not
  parse with a JSON:API 400 naming the parser's complaint (`api/FR-006`).
  Every other path keeps `Plug.Parsers`' own behaviour.
  """
  @moduledoc tier: :public
  @behaviour Plug

  alias LagrangeWeb.Api.Errors

  @impl Plug
  def init(opts), do: Plug.Parsers.init(opts)

  @impl Plug
  def call(%Plug.Conn{request_path: "/api/v1/" <> _} = conn, opts) do
    Plug.Parsers.call(conn, opts)
  rescue
    error in [Plug.Parsers.ParseError, Plug.Parsers.BadEncodingError] ->
      Errors.send_errors(conn, 400, [
        Errors.error(400, code: "malformed_body", detail: detail(error))
      ])
  end

  def call(conn, opts), do: Plug.Parsers.call(conn, opts)

  defp detail(%Plug.Parsers.ParseError{exception: inner}) when is_exception(inner),
    do: "The body is not valid JSON: " <> Exception.message(inner)

  defp detail(error), do: "The body could not be read: " <> Exception.message(error)
end
