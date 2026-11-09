defmodule LagrangeWeb.Api.Errors do
  @moduledoc """
  JSON:API error documents for the routes and plugs AshJsonApi does not
  render (`api/FR-006`). Each error carries `status`, `code`, `title` and
  `detail`, and `source` when a part of the request is at fault.
  """
  @moduledoc tier: :public
  import Plug.Conn

  @json_api "application/vnd.api+json"

  @titles %{
    400 => "Bad request",
    401 => "Unauthenticated",
    403 => "Forbidden",
    404 => "Not found",
    409 => "Conflict",
    422 => "Unprocessable entity",
    429 => "Too many requests",
    500 => "Internal server error"
  }

  @doc "The media type every API answer carries."
  @spec media_type() :: String.t()
  def media_type, do: @json_api

  @doc """
  One error object; `fields` may set `:code`, `:detail` and `:source`.
  """
  @spec error(pos_integer(), keyword()) :: map()
  def error(status, fields \\ []) do
    %{
      "status" => Integer.to_string(status),
      "code" => Keyword.get(fields, :code, code(status)),
      "title" => Map.get(@titles, status, "Error"),
      "detail" => Keyword.get(fields, :detail, Map.get(@titles, status, "Error"))
    }
    |> put_source(Keyword.get(fields, :source))
  end

  @doc "The not-found error, identical for a missing and a foreign resource."
  @spec not_found() :: map()
  def not_found,
    do: error(404, code: "not_found", detail: "No such resource is visible to this token.")

  @doc "Sends `errors` with `status` and halts."
  @spec send_errors(Plug.Conn.t(), pos_integer(), [map()]) :: Plug.Conn.t()
  def send_errors(conn, status, errors) do
    conn
    |> put_resp_content_type(@json_api, nil)
    |> send_resp(status, JSON.encode!(%{"errors" => errors}))
    |> halt()
  end

  defp put_source(error, nil), do: error
  defp put_source(error, source), do: Map.put(error, "source", source)

  defp code(status),
    do: @titles |> Map.get(status, "error") |> String.downcase() |> String.replace(" ", "_")
end
