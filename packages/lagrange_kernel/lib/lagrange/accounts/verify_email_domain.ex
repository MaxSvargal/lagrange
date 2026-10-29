defmodule Lagrange.Accounts.VerifyEmailDomain do
  @moduledoc """
  Observes whether an email domain claim's own token is published at
  `_axonn-join.<domain>`, the way a hostname is proven:

    * Only the claim's own token counts; a value left by another claimant
      proves nothing.
    * Its own label, never `_axonn-challenge`, so a hostname proof cannot open
      an organization.
    * Values from the untrusted zone are never echoed; the count is enough.
    * It writes nothing; its caller runs `mark_verified`.

  The TXT lookup defaults to the platform's `Lagrange.Verification.Resolver`
  (`platform/FR-034/S2`).
  """
  alias Lagrange.Accounts.EmailDomainClaim

  @default_verification_window_hours 72

  @type txt_fun :: (String.t() -> {:ok, [String.t()]} | {:error, term()})
  @type refusal ::
          {:txt_mismatch, published: non_neg_integer()} | {:txt_lookup_failed, term()}

  @doc """
  `:ok` when `claim`'s own token is among the TXT values at its join name,
  otherwise the reason. Never raises on a lookup that errors.
  """
  @spec verify(EmailDomainClaim.t(), txt_fun()) :: :ok | {:error, refusal()}
  def verify(
        %EmailDomainClaim{domain: domain, verification_token: token},
        txt_fun \\ &Lagrange.Verification.Resolver.txt/1
      )
      when is_function(txt_fun, 1) do
    case txt_fun.(EmailDomainClaim.join_name(domain)) do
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

  @doc """
  How long a claim may stay unproven before the expiry sweep removes it.
  `config :lagrange_platform, Lagrange.Accounts, join_verification_window_hours: n`.
  """
  @spec verification_window_hours() :: pos_integer()
  def verification_window_hours do
    :lagrange_platform
    |> Lagrange.Config.get_env(Lagrange.Accounts, [])
    |> Keyword.get(:join_verification_window_hours, @default_verification_window_hours)
  end
end
