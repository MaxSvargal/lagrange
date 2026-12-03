defmodule Lagrange.ChallengeToken do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  A value a person publishes in DNS to prove they control a zone, and the
  comparison that reads it back.

  Lives outside `Lagrange.Accounts` because identity code may not mint raw random
  tokens, and a DNS challenge authenticates nobody and is public on purpose.
  It belongs to no domain. Hosting mints the same shape for hostnames.
  """

  @token_bytes 32

  @doc "256 bits from the CSPRNG, url-safe base64, no padding."
  @spec mint() :: String.t()
  def mint, do: Base.url_encode64(:crypto.strong_rand_bytes(@token_bytes), padding: false)

  @doc """
  Whether a value read from a zone is `token`, in constant time. `false` for
  anything that is not a binary of the same length.
  """
  @spec matches?(term(), term()) :: boolean()
  def matches?(observed, token)
      when is_binary(observed) and is_binary(token) and byte_size(observed) == byte_size(token),
      do: :crypto.hash_equals(observed, token)

  def matches?(_observed, _token), do: false
end
