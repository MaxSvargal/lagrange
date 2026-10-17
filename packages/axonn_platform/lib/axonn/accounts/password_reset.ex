defmodule Axonn.Accounts.PasswordReset do
  @moduledoc """
  The password-reset request, answered rather than acknowledged.

  The library's reset request returns `:ok` for every input. This variant
  reports what happened, at an operator's request:

  - `{:error, :no_account}` — nothing is registered under that address.
  - `:ok` — the mail provider *accepted* the message
    (`IdentityMail.deliver_now/1` waits for the answer).
  - `:deferred` — the provider is at its daily limit or refuses its credential;
    the message is queued and will be sent later (`accounts/FR-036`,
    `accounts/FR-009`). The person is told it is on its
    way, as for `:ok`.
  - `{:error, reason}` — the provider refused it or could not be reached.

  This is a deliberate account-enumeration oracle, a product decision. To
  revisit it, make `{:error, :no_account}` and `:ok` indistinguishable; the
  rate limit in front keeps it slow meanwhile.

  Nothing here runs inside a transaction, which `deliver_now/1` requires.
  """

  alias Axonn.Accounts.IdentityMail
  alias Axonn.Accounts.User
  alias Axonn.Accounts.User.Senders.SendPasswordResetEmail
  alias AshAuthentication.Info
  alias AshAuthentication.Strategy.Password

  @typedoc "What the caller is told. See the moduledoc."
  @type outcome :: :ok | :deferred | {:error, :no_account} | {:error, term()}

  @doc """
  Send password reset instructions to `email` and report the verdict.
  """
  @spec request(String.t()) :: outcome()
  def request(email) when is_binary(email) do
    email = String.trim(email)

    with {:ok, user} <- lookup(email),
         {:ok, strategy} <- strategy(),
         {:ok, token} <- token(strategy, user) do
      user
      |> SendPasswordResetEmail.build(token)
      |> IdentityMail.deliver_now()
    end
  end

  # `authorize?: false`: the caller is anonymous by definition -- they are
  # asking for a reset because they cannot sign in.
  defp lookup(""), do: {:error, :no_account}

  defp lookup(email) do
    case Axonn.Accounts.get_user_by_email(email, authorize?: false) do
      {:ok, nil} -> {:error, :no_account}
      {:ok, user} -> {:ok, user}
      {:error, error} -> lookup_error(error)
    end
  end

  # Only a genuine "no such row" becomes `:no_account`; a connection failure
  # must not tell a visitor their account does not exist.
  defp lookup_error(error) do
    error
    |> Map.get(:errors, [error])
    |> List.wrap()
    |> Enum.any?(&match?(%Ash.Error.Query.NotFound{}, &1))
    |> if do
      {:error, :no_account}
    else
      {:error, error}
    end
  end

  defp strategy do
    case Info.strategy(User, :password) do
      {:ok, strategy} -> {:ok, strategy}
      :error -> {:error, :password_strategy_unavailable}
    end
  end

  defp token(strategy, user) do
    case Password.reset_token_for(strategy, user) do
      {:ok, token} -> {:ok, token}
      :error -> {:error, :token_generation_failed}
    end
  end
end
