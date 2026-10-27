defmodule Lagrange.Verification.Resolver.Inet do
  @moduledoc """
  `Lagrange.Verification.Resolver` over OTP's own resolver.

  No external DNS dependency: OTP already ships the two record-type
  lookups this needs. DNS-over-HTTPS through `Req` was the other
  candidate and is worse -- it makes a third-party resolver a dependency
  of a certificate authorization decision, and gives that resolver the
  ability to authorize by lying.

  The chain is followed here, not in the caller: `:inet_res.lookup/3`
  answers one hop, and a customer whose provider chains through a CDN
  before the derived address is ordinary, so hops are followed until the
  name stops having a CNAME. `@max_hops` and the seen-set are both
  required: the seen-set catches a cycle, the hop cap an abusively long
  chain, and either would otherwise stall an Oban worker on a hostname
  anybody may attach.

  Failures are values: every lookup is wrapped, so a resolver that is
  down, slow, or answering nonsense produces `{:error, _}` and leaves
  the registration `:pending`, never an exception escaping into the
  sweep where it would abort the pass and leave every later registration
  unchecked.
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Verification.Resolver

  @max_hops 8

  @impl Lagrange.Verification.Resolver
  def cname_chain(hostname) when is_binary(hostname) do
    {:ok, follow(normalize(hostname), @max_hops, [], MapSet.new())}
  rescue
    exception -> {:error, {:cname_lookup_failed, Exception.message(exception)}}
  end

  @impl Lagrange.Verification.Resolver
  def txt(name) when is_binary(name) do
    values =
      name
      |> normalize()
      |> String.to_charlist()
      |> :inet_res.lookup(:in, :txt)
      |> Enum.map(fn chunks -> Enum.map_join(chunks, &List.to_string/1) end)

    {:ok, values}
  rescue
    exception -> {:error, {:txt_lookup_failed, Exception.message(exception)}}
  end

  # Reverse-accumulated so the chain reads outermost-first, which is the order
  # `Verify` states its rule in ("terminates at").
  defp follow(_name, 0, acc, _seen), do: Enum.reverse(acc)

  defp follow(name, hops, acc, seen) do
    case :inet_res.lookup(String.to_charlist(name), :in, :cname) do
      [target | _] ->
        next = target |> List.to_string() |> normalize()

        if MapSet.member?(seen, next) do
          # A cycle. What has been seen so far is still the honest answer; it
          # simply does not terminate at anything, so no proof is built from it.
          Enum.reverse(acc)
        else
          follow(next, hops - 1, [next | acc], MapSet.put(seen, next))
        end

      _ ->
        Enum.reverse(acc)
    end
  end

  # Trailing dot stripped and case folded, so a chain answered as
  # `Env-Proj-Ab12.Example.Com.` compares equal to the derived address
  # `NormalizeHostname` produced.
  defp normalize(name) do
    name |> String.trim_trailing(".") |> String.downcase()
  end
end
