defmodule LagrangePayments.RemoteIp do
  @moduledoc """
  The address a provider's notification came from (`design/FR-335`, design
  D5): the connection's peer, or, when that peer is a trusted proxy, the
  last address of its `X-Forwarded-For`, which is the one the proxy saw.
  A forwarded header from any other peer is ignored, so it cannot claim an
  address.

  Trusted proxies are `config :lagrange_payments, :trusted_proxies`, a list
  of CIDR strings; unset, they are loopback and the private networks the
  platform's proxy reaches an application from.
  """
  @moduledoc tier: :internal

  import Bitwise

  @private ~w(127.0.0.0/8 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 ::1/128 fc00::/7)

  @doc "The client address of `conn`."
  @spec client(Plug.Conn.t()) :: :inet.ip_address()
  def client(%Plug.Conn{remote_ip: peer} = conn) do
    with true <- in_any?(peer, trusted()),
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

  defp forwarded(conn) do
    conn
    |> Plug.Conn.get_req_header("x-forwarded-for")
    |> Enum.flat_map(&String.split(&1, ","))
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  defp parse(text), do: text |> String.to_charlist() |> :inet.parse_strict_address()

  defp to_integer({a, b, c, d}), do: (a <<< 24) + (b <<< 16) + (c <<< 8) + d

  defp to_integer(address) when tuple_size(address) == 8,
    do: address |> Tuple.to_list() |> Enum.reduce(0, &((&2 <<< 16) + &1))

  defp trusted, do: Application.get_env(:lagrange_payments, :trusted_proxies, @private)
end
