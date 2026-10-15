defmodule Axonn.Engine.Digest do
  @moduledoc """
  The one digest of the agent platform (`agents/FR-290`): SHA-256 over JSON
  with sorted keys, as lowercase hex.

  The manifest, a method pass's instruction text, versioned configuration
  rows and the atlas all call `canonical/1`; other texts cite it rather than
  define a digest of their own.

  Sorted keys at every depth make the digest independent of map order, so
  two equal values always digest equally whatever built them. Atom keys and
  string keys of the same name digest alike, because JSON has only strings.
  """

  @compile {:no_warn_undefined, Decimal}

  @doc "The canonical digest of any JSON-encodable term."
  @spec canonical(term()) :: String.t()
  def canonical(term) do
    :sha256
    |> :crypto.hash(JSON.encode_to_iodata!(term, &encode/2))
    |> Base.encode16(case: :lower)
  end

  @doc "SHA-256 of raw bytes, as lowercase hex."
  @spec bytes(iodata()) :: String.t()
  def bytes(iodata), do: :sha256 |> :crypto.hash(iodata) |> Base.encode16(case: :lower)

  # A decimal is written in plain notation, never with an exponent.
  defp encode(%{__struct__: Decimal} = decimal, encoder),
    do: encoder.(Decimal.to_string(decimal, :normal), encoder)

  defp encode(%_{} = struct, encoder), do: JSON.protocol_encode(struct, encoder)

  defp encode(map, encoder) when is_map(map) do
    map
    |> Enum.map(fn {key, value} -> {to_string(key), value} end)
    |> Enum.sort_by(&elem(&1, 0))
    |> :json.encode_key_value_list(encoder)
  end

  defp encode(other, encoder), do: JSON.protocol_encode(other, encoder)
end
