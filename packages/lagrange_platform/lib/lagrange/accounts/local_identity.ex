defmodule Lagrange.Accounts.LocalIdentity do
  @moduledoc """
  Establishes the single identity of a self-contained local deployment, which
  must not need the platform, an identity provider or a mailbox. `establish/1`
  returns the deployment's user, creating it on first run.

  Not wired into the host's supervision tree: the hosted deployment shares it
  and must not gain a user at boot.

    * The address is auto-confirmed (`:establish_local_identity` is in
      `auto_confirm_actions`), so no confirmation mail is needed.
    * The caller's install step supplies the password. Never generate it here:
      a random password is one nobody knows, on the only account.
    * The address is configuration with a local default (see `email/0`).

  Idempotent: two racing boots resolve on the `:unique_email` identity and the
  loser re-reads the winner's row.

  `authorize?: false` because no actor exists before the first identity. The
  bypass stays in this module so the hosted deployment's policies stay closed.
  """
  @moduledoc tier: :internal

  alias Lagrange.Accounts
  alias Lagrange.Accounts.User

  @default_email "owner@localhost"

  @typedoc "Whether this call created the identity or found one already there."
  @type origin :: :created | :existing

  @doc """
  The address the local identity is established under.

  Configurable, with a local default. An absent value is not an error: here it
  is only a label on a single-user machine.
  """
  @spec email() :: String.t()
  def email do
    case Lagrange.Config.get_env(:lagrange_platform, :local_identity_email) do
      value when is_binary(value) and value != "" -> value
      _absent -> @default_email
    end
  end

  @doc """
  Returns the local deployment's user, creating it on first run.

  Options:

    * `:email` — overrides `email/0`.
    * `:password` — required only on first run; `{:error, :password_required}`
      when missing and no user exists. Later calls are lookups.

  """
  @spec establish(keyword()) :: {:ok, User.t(), origin()} | {:error, term()}
  def establish(opts \\ []) do
    address = Keyword.get_lazy(opts, :email, &email/0)

    case {fetch(address), Keyword.fetch(opts, :password)} do
      {{:ok, user}, _password} -> {:ok, user, :existing}
      {:error, {:ok, password}} -> create(address, password)
      {:error, :error} -> {:error, :password_required}
    end
  end

  @doc """
  `establish/1`, raising on failure and returning only the user.
  """
  @spec establish!(keyword()) :: User.t()
  def establish!(opts \\ []) do
    case establish(opts) do
      {:ok, user, _origin} ->
        user

      {:error, reason} ->
        raise "could not establish the local identity: #{inspect(reason)}"
    end
  end

  defp create(address, password) do
    User
    |> Ash.Changeset.for_create(
      :establish_local_identity,
      %{email: address, password: password},
      authorize?: false
    )
    |> Ash.create()
    |> case do
      {:ok, user} ->
        {:ok, user, :created}

      {:error, error} ->
        # Most likely a concurrent first run won on `:unique_email`. Re-read:
        # there is one local user, which is what the caller asked for.
        case fetch(address) do
          {:ok, user} -> {:ok, user, :existing}
          :error -> {:error, error}
        end
    end
  end

  defp fetch(address) do
    case Accounts.get_user_by_email(address, authorize?: false) do
      {:ok, %User{} = user} -> {:ok, user}
      _absent -> :error
    end
  end
end
