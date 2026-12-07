defmodule PaymentProviders.IpRange do
  @moduledoc """
  Whether an address is inside a CIDR range, for providers that verify a
  notification by the address it came from. The address is the one the
  caller's proxy plug left in `conn.remote_ip`.
  """
  @moduledoc tier: :internal

  import Bitwise

  @doc "Whether `address` is inside one of `ranges` (CIDR strings or single addresses)."
  @spec in_any?(:inet.ip_address(), [String.t()]) :: boolean()
  def in_any?(address, ranges), do: Enum.any?(ranges, &in_range?(address, &1))

  @doc "Whether `address` is inside `range`, a CIDR string or a single address."
  @spec in_range?(:inet.ip_address(), String.t()) :: boolean()
  def in_range?(address, range) do
    {base, bits} = split(range)

    with {:ok, base} <- parse(base),
         true <- tuple_size(base) == tuple_size(address) do
      width = tuple_size(address) * if(tuple_size(address) == 4, do: 8, else: 16)
      prefix = bits || width
      shift = width - prefix
      bsr(to_integer(address), shift) == bsr(to_integer(base), shift)
    else
      _other -> false
    end
  end

  defp split(range) do
    case String.split(range, "/", parts: 2) do
      [base, bits] -> {base, String.to_integer(bits)}
      [base] -> {base, nil}
    end
  end

  defp parse(text), do: text |> String.to_charlist() |> :inet.parse_strict_address()

  defp to_integer({a, b, c, d}), do: (a <<< 24) + (b <<< 16) + (c <<< 8) + d

  defp to_integer(address) when tuple_size(address) == 8,
    do: address |> Tuple.to_list() |> Enum.reduce(0, &((&2 <<< 16) + &1))
end
