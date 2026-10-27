defmodule Lagrange.Accounts.ApiToken.Secret do
  @moduledoc """
  Minting, hashing and checking an API token's secret (`accounts/FR-038`).
  """
  @moduledoc tier: :internal
  alias Lagrange.Accounts.ApiToken

  @prefix "axn_"
  @shown 12
  @touch_after_seconds 60

  @doc "A fresh secret and the prefix a list shows for it."
  @spec mint() :: {String.t(), String.t()}
  def mint do
    secret = @prefix <> Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)
    {secret, binary_part(secret, 0, @shown)}
  end

  @spec hash(String.t()) :: binary()
  def hash(secret), do: :crypto.hash(:sha256, secret)

  @doc "The live token `secret` names with its `user`, or `{:error, :invalid_token}`."
  @spec authenticate(term()) :: {:ok, ApiToken.t()} | {:error, :invalid_token}
  def authenticate(@prefix <> _ = secret) do
    digest = hash(secret)

    with {:ok, %ApiToken{} = token} <- by_hash(digest),
         true <- Plug.Crypto.secure_compare(token.secret_hash, digest),
         true <- live?(token, DateTime.utc_now()),
         {:ok, token} <- Ash.load(token, :user, authorize?: false) do
      {:ok, touch(token)}
    else
      _refused -> {:error, :invalid_token}
    end
  end

  def authenticate(_secret), do: {:error, :invalid_token}

  defp by_hash(digest) do
    ApiToken
    |> Ash.Query.for_read(:by_secret_hash, %{secret_hash: digest}, authorize?: false)
    |> Ash.read_one(authorize?: false)
  end

  defp live?(%{revoked_at: %DateTime{}}, _now), do: false
  defp live?(%{expires_at: %DateTime{} = expires_at}, now), do: DateTime.after?(expires_at, now)
  defp live?(_token, _now), do: true

  defp touch(%{last_used_at: %DateTime{} = at} = token) do
    if DateTime.diff(DateTime.utc_now(), at) < @touch_after_seconds,
      do: token,
      else: touched(token)
  end

  defp touch(token), do: touched(token)

  defp touched(token) do
    case Ash.update(token, %{}, action: :touch, tenant: token.tenant_id, authorize?: false) do
      {:ok, touched} -> %{touched | user: token.user}
      {:error, _stale} -> token
    end
  end
end
