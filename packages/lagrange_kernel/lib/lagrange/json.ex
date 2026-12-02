defmodule Lagrange.Json do
  use Lagrange.Boundary, top_level?: true

  @moduledoc """
  Reading a JSON object out of an HTTP response body, which a client may hand
  over still encoded or already decoded.
  """
  @moduledoc tier: :public

  @doc "The body as a map: kept when already one, decoded when a JSON object, else `:error`."
  @spec decode_object(term()) :: {:ok, map()} | :error
  def decode_object(body) when is_map(body), do: {:ok, body}

  def decode_object(body) when is_binary(body) do
    case Jason.decode(body) do
      {:ok, decoded} when is_map(decoded) -> {:ok, decoded}
      _undecodable -> :error
    end
  end

  def decode_object(_body), do: :error
end
