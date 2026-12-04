defmodule Lagrange.Accounts.PasswordReset do
  @moduledoc """
  The password-reset request, answered the same for every address.

  `request/2` only enqueues this job, so whether an account exists changes
  neither the answer nor how long it takes. The job looks the address up and,
  when it belongs to someone, hands the reset mail to `IdentityMail`, which
  holds it through the provider's daily limit (`accounts/FR-036`).
  """
  @moduledoc tier: :extension

  use Oban.Worker, queue: :identity_mail, max_attempts: 5

  alias Lagrange.Accounts.IdentityMail
  alias Lagrange.Accounts.Locale
  alias Lagrange.Accounts.User
  alias Lagrange.Accounts.User.Senders.SendPasswordResetEmail
  alias AshAuthentication.Info
  alias AshAuthentication.Strategy.Password

  @doc """
  Queue password reset instructions for `email`, written in the account's
  stored language, else in `locale`.

  `:ok` whether or not an account has that address; `{:error, reason}` only
  when the request could not be queued.
  """
  @spec request(String.t(), Locale.t()) :: :ok | {:error, term()}
  def request(email, locale \\ Locale.default()) when is_binary(email) do
    case String.trim(email) do
      "" ->
        :ok

      email ->
        %{"email" => email, "locale" => to_string(locale)}
        |> new()
        |> Oban.insert()
        |> case do
          {:ok, _job} -> :ok
          {:error, reason} -> {:error, reason}
        end
    end
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"email" => email} = args}) do
    with {:ok, user} <- lookup(email),
         {:ok, token} <- token(user),
         {:ok, _job} <-
           user
           |> SendPasswordResetEmail.build(token, user.locale || locale(args))
           |> IdentityMail.deliver_later() do
      :ok
    end
  end

  defp locale(args) do
    case Locale.match(Map.get(args, "locale")) do
      {:ok, locale} -> locale
      _unknown -> Locale.default()
    end
  end

  defp lookup(email) do
    case Lagrange.Accounts.get_user_by_email(email, authorize?: false) do
      {:ok, nil} -> {:cancel, :no_account}
      {:ok, user} -> {:ok, user}
      {:error, error} -> lookup_error(error)
    end
  end

  defp lookup_error(error) do
    error
    |> Map.get(:errors, [error])
    |> List.wrap()
    |> Enum.any?(&match?(%Ash.Error.Query.NotFound{}, &1))
    |> if(do: {:cancel, :no_account}, else: {:error, error})
  end

  defp token(user) do
    with {:ok, strategy} <- Info.strategy(User, :password),
         {:ok, token} <- Password.reset_token_for(strategy, user) do
      {:ok, token}
    else
      :error -> {:cancel, :token_unavailable}
    end
  end
end
