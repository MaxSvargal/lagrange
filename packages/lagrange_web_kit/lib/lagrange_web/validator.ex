defmodule LagrangeWeb.Validator do
  @moduledoc """
  Matches a request's `if-none-match` against the entity tag of the response it
  would get (`assets/FR-010`). `*` matches nothing: callers
  may ask before they know the representation exists.
  """
  @moduledoc tier: :public

  @doc "Whether `if-none-match` lists `etag`, compared weakly."
  @spec fresh?(Plug.Conn.t(), String.t()) :: boolean()
  def fresh?(%Plug.Conn{} = conn, etag) when is_binary(etag) do
    conn
    |> Plug.Conn.get_req_header("if-none-match")
    |> Enum.flat_map(&String.split(&1, ","))
    |> Enum.any?(&(opaque(&1) == etag))
  end

  defp opaque(tag) do
    case String.trim(tag) do
      "W/" <> strong -> strong
      strong -> strong
    end
  end
end
