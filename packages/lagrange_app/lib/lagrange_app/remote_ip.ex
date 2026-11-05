defmodule LagrangeApp.RemoteIp do
  @moduledoc """
  The address a request came from: the connection's peer,
  or, when that peer is a trusted proxy, the last address of its
  `X-Forwarded-For`, the one the proxy saw. A forwarded header from any
  other peer is ignored, so it cannot claim an address.
  """
  @moduledoc tier: :public

  import Bitwise

  @private ~w(127.0.0.0/8 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 ::1/128 fc00::/7)

  @doc "Loopback and the private networks: the trusted proxies when none are configured."
  @spec private() :: [String.t()]
  def private, do: @private

  @doc "The client address of `conn`, trusting the proxies in `trusted` (CIDR strings)."
  @spec client(%{remote_ip: :inet.ip_address(), req_headers: [{String.t(), String.t()}]}, [
          String.t()
        ]) :: :inet.ip_address()
  def client(%{remote_ip: peer} = conn, trusted \\ @private) do
    with true <- in_any?(peer, trusted),
         [_ | _] = forwarded <- forwarded(conn),
         {:ok, address} <- forwarded |> List.last() |> parse() do
      address
    else
      _peer_is_the_client -> peer
    end
  end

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
      shift = width - (bits || width)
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

  defp forwarded(%{req_headers: headers}) do
    for {"x-forwarded-for", value} <- headers,
        address <- String.split(value, ","),
        address = String.trim(address),
        address != "",
        do: address
  end

  defp parse(text), do: text |> String.to_charlist() |> :inet.parse_strict_address()

  defp to_integer({a, b, c, d}), do: (a <<< 24) + (b <<< 16) + (c <<< 8) + d

  defp to_integer(address) when tuple_size(address) == 8,
    do: address |> Tuple.to_list() |> Enum.reduce(0, &((&2 <<< 16) + &1))
end
