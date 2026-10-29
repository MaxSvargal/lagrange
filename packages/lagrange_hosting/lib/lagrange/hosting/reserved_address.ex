defmodule Lagrange.Hosting.ReservedAddress do
  @moduledoc """
  The literal addresses a grant is refused for beyond
  `ExSandbox.Egress.Allowlist`'s classes (`sandbox/FR-234`): shared address
  space (`100.64.0.0/10`, which holds a cloud's metadata endpoint), IETF
  protocol assignments (`192.0.0.0/24`), benchmarking (`198.18.0.0/15`),
  multicast, reserved and broadcast, and an IPv6 address that embeds an IPv4
  one (NAT64 `64:ff9b::/96`, 6to4 `2002::/16`, mapped `::ffff:0:0/96`) the
  library or this module refuses.
  """

  import Bitwise

  alias ExSandbox.Egress.Allowlist

  @type class :: :shared_address | :ietf_protocol | :benchmarking | :multicast | :reserved

  @doc "The address `host` spells, or nil for a name."
  @spec address(String.t()) :: :inet.ip_address() | nil
  def address(host) when is_binary(host) do
    case host
         |> String.trim_leading("[")
         |> String.trim_trailing("]")
         |> to_charlist()
         |> :inet.parse_address() do
      {:ok, address} -> address
      {:error, _} -> nil
    end
  end

  @doc "Whether `host` is an address rather than a name."
  @spec literal?(String.t()) :: boolean()
  def literal?(host), do: address(host) != nil

  @doc "The class `host` is refused for here, or nil."
  @spec class(String.t()) :: class() | Allowlist.class() | nil
  def class(host) do
    case address(host) do
      nil -> nil
      address -> address_class(address)
    end
  end

  @doc "Why a host of `class` is refused, naming the class."
  @spec describe(atom()) :: String.t()
  def describe(:shared_address),
    do: "names shared address space, which holds a cloud's metadata endpoint (:shared_address)"

  def describe(:ietf_protocol),
    do: "names an IETF protocol address, which holds a cloud's metadata endpoint (:ietf_protocol)"

  def describe(:benchmarking), do: "names a benchmarking address (:benchmarking)"
  def describe(:multicast), do: "names a multicast address (:multicast)"
  def describe(:reserved), do: "names a reserved or broadcast address (:reserved)"
  def describe(class), do: "#{Allowlist.describe_class(class)} (#{inspect(class)})"

  defp address_class({100, b, _, _}) when b in 64..127, do: :shared_address
  defp address_class({192, 0, 0, _}), do: :ietf_protocol
  defp address_class({198, b, _, _}) when b in 18..19, do: :benchmarking
  defp address_class({a, _, _, _}) when a in 224..239, do: :multicast
  defp address_class({a, _, _, _}) when a >= 240, do: :reserved
  defp address_class({_, _, _, _}), do: nil
  defp address_class({0x64, 0xFF9B, 0, 0, 0, 0, ab, cd}), do: embedded(ab, cd)
  defp address_class({0x2002, ab, cd, _, _, _, _, _}), do: embedded(ab, cd)
  defp address_class({0, 0, 0, 0, 0, 0xFFFF, ab, cd}), do: embedded(ab, cd)
  defp address_class({a, _, _, _, _, _, _, _}) when a >= 0xFF00, do: :multicast
  defp address_class(_address), do: nil

  defp embedded(ab, cd) do
    ipv4 = {ab >>> 8, ab &&& 0xFF, cd >>> 8, cd &&& 0xFF}
    Allowlist.classify(ipv4) || address_class(ipv4)
  end
end
