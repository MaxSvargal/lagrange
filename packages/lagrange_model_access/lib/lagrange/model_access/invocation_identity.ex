defmodule Lagrange.ModelAccess.InvocationIdentity do
  @moduledoc """
  How an invocation is identified for deduplication, and how much that identity
  is worth. The CLI observes an identity; this module defines it, for
  `Lagrange.ModelAccess.Consumption.record_delegated/3` and the ledger's `identity_origin`.

  The origin is recorded because a provider-minted identity can collapse a
  duplicate report, while a platform-minted nonce cannot.

  `:unidentifiable` says no key was observed and triggers the platform to
  synthesize one and say so. It is not a `nil` key, so no `||` can synthesize
  an identity silently.
  """
  @moduledoc tier: :internal

  @origins [:preset, :platform_synthesized, :backend_reported]

  @typedoc """
  Where an invocation's identity came from.

    * `:backend_reported` -- both halves came from the provider. Worth
      deduplicating against.
    * `:preset` -- the caller supplied the session id and the provider agreed to
      it, so the correlation is the platform's but the uuid is the backend's.
    * `:platform_synthesized` -- the platform minted it. Collapses nothing.
  """
  @type origin :: :preset | :platform_synthesized | :backend_reported

  @typedoc "An observed identity, or the term saying there was none."
  @type reading :: {:ok, t()} | :unidentifiable

  @typedoc "The two halves of a provider-minted identity, plus where it came from."
  @type t :: %{
          required(:session_id) => String.t(),
          required(:result_uuid) => String.t(),
          required(:key_origin) => origin()
        }

  @doc "Every identity origin the ledger can record."
  @spec origins() :: [origin(), ...]
  def origins, do: @origins

  @doc "The term returned when no identity could be observed."
  @spec unidentifiable() :: :unidentifiable
  def unidentifiable, do: :unidentifiable

  @doc "Whether an identity was observed at all."
  @spec identified?(reading()) :: boolean()
  def identified?(:unidentifiable), do: false
  def identified?({:ok, identity}) when is_map(identity), do: true
end
