defmodule Lagrange.Accounts.VerifyEmailDomain do
  @moduledoc """
  Observes whether an email domain claim's own token is published at
  `_<slug>-join.<domain>`, the way a hostname is proven:

    * Only the claim's own token counts; a value left by another claimant
      proves nothing.
    * Its own label, never `_<slug>-challenge`, so a hostname proof cannot open
      an organization.
    * Values from the untrusted zone are never echoed; the count is enough.
    * It writes nothing; its caller runs `mark_verified`.

  The TXT lookup defaults to the platform's `Lagrange.Verification.Resolver`
  (`platform/FR-034/S2`).
  """
  alias Lagrange.Accounts.EmailDomainClaim

  @type txt_fun :: (String.t() -> {:ok, [String.t()]} | {:error, term()})
  @type refusal ::
          {:txt_mismatch, published: non_neg_integer()} | {:txt_lookup_failed, term()}

  @doc """
  `:ok` when `claim`'s own token is among the TXT values at one of its join
  names, otherwise the reason at the first. Never raises on a lookup that errors.
  """
  @spec verify(EmailDomainClaim.t(), txt_fun()) :: :ok | {:error, refusal()}
  def verify(
        %EmailDomainClaim{domain: domain, verification_token: token},
        txt_fun \\ &Lagrange.Verification.Resolver.txt/1
      )
      when is_function(txt_fun, 1) do
    [first | rest] = EmailDomainClaim.join_names(domain)

    with {:error, _} = refused <- published(first, token, txt_fun) do
      if Enum.any?(rest, &(published(&1, token, txt_fun) == :ok)), do: :ok, else: refused
    end
  end

  defp published(name, token, txt_fun) do
    case txt_fun.(name) do
      {:ok, values} when is_list(values) ->
        if Enum.any?(values, &Lagrange.ChallengeToken.matches?(&1, token)) do
          :ok
        else
          {:error, {:txt_mismatch, published: length(values)}}
        end

      {:error, reason} ->
        {:error, {:txt_lookup_failed, reason}}
    end
  end
end
