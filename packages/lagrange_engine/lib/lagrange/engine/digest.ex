defmodule Lagrange.Engine.Digest do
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
  @moduledoc tier: :public

  @doc "The canonical digest of any JSON-encodable term."
  @spec canonical(term()) :: String.t()
  def canonical(term) do
    :sha256
    |> :crypto.hash(Jason.encode_to_iodata!(sorted(term)))
    |> Base.encode16(case: :lower)
  end

  @doc "SHA-256 of raw bytes, as lowercase hex."
  @spec bytes(iodata()) :: String.t()
  def bytes(iodata), do: :sha256 |> :crypto.hash(iodata) |> Base.encode16(case: :lower)

  @doc "`bytes/1` over chunks: `bytes_init/0`, then `bytes_update/2` per chunk, then `bytes_final/1`."
  @spec bytes_init() :: :crypto.hash_state()
  def bytes_init, do: :crypto.hash_init(:sha256)

  @spec bytes_update(:crypto.hash_state(), iodata()) :: :crypto.hash_state()
  def bytes_update(state, chunk), do: :crypto.hash_update(state, chunk)

  @spec bytes_final(:crypto.hash_state()) :: String.t()
  def bytes_final(state), do: state |> :crypto.hash_final() |> Base.encode16(case: :lower)

  # A struct (`DateTime`, `Decimal`) encodes through its own `Jason.Encoder`.
  defp sorted(%_{} = struct), do: struct

  defp sorted(map) when is_map(map) do
    map
    |> Enum.map(fn {key, value} -> {to_string(key), sorted(value)} end)
    |> Enum.sort_by(&elem(&1, 0))
    |> Jason.OrderedObject.new()
  end

  defp sorted(list) when is_list(list), do: Enum.map(list, &sorted/1)
  defp sorted(other), do: other
end
