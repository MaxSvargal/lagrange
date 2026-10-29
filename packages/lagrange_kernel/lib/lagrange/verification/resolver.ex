defmodule Lagrange.Verification.Resolver do
  @moduledoc """
  The platform's DNS lookup seam (`platform/FR-034`): the CNAME chain and
  TXT records that custom-domain and email-domain verification observe.

  A behaviour, so verification runs with no network in tests. It answers
  questions and decides nothing: whether an answer proves control is the
  caller's, such as `Lagrange.Accounts.VerifyEmailDomain`.
  Configured with `config :lagrange_platform, Lagrange.Verification.Resolver, implementation:`.
  """
  @moduledoc tier: :extension

  @doc """
  The chain of CNAME targets `hostname` resolves through, outermost first.

  An empty list means the name has no CNAME — an A record, or nothing at all.
  Both are ordinary answers rather than errors: a hostname nobody has pointed
  anywhere is the common case while a customer is still editing their zone.
  """
  @callback cname_chain(String.t()) :: {:ok, [String.t()]} | {:error, term()}

  @doc """
  The TXT strings published at `name`, each already joined from the character
  strings a single TXT record is split into on the wire.
  """
  @callback txt(String.t()) :: {:ok, [String.t()]} | {:error, term()}

  @default_implementation Lagrange.Verification.Resolver.Inet

  @doc """
  The configured implementation.

  Defaults to `Lagrange.Verification.Resolver.Inet`. Defaulting here is safe:
  the fallback is the real resolver, so a missing configuration means
  verification asks the network rather than accepting a canned answer.
  """
  @spec implementation() :: module()
  def implementation do
    Lagrange.Config.get_env(:lagrange_platform, __MODULE__, [])[:implementation] ||
      @default_implementation
  end

  @doc "See `c:cname_chain/1`."
  @spec cname_chain(String.t()) :: {:ok, [String.t()]} | {:error, term()}
  def cname_chain(hostname), do: implementation().cname_chain(hostname)

  @doc "See `c:txt/1`."
  @spec txt(String.t()) :: {:ok, [String.t()]} | {:error, term()}
  def txt(name), do: implementation().txt(name)
end
