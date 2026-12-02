defmodule Lagrange.Accounts.ConfirmationResend do
  @moduledoc """
  Mails a fresh confirmation link to an unconfirmed account
  (`accounts/FR-025`). Called after the account's own password was accepted,
  so only its owner can ask for one.
  """
  @moduledoc tier: :extension

  alias Lagrange.Accounts.User
  alias AshAuthentication.AddOn.Confirmation

  @spec resend(User.t()) :: :ok | {:error, term()}
  def resend(%User{confirmed_at: nil} = user) do
    strategy = AshAuthentication.Info.strategy!(User, :confirm_new_user)

    changeset =
      user
      |> Ash.Changeset.new()
      |> Ash.Changeset.force_change_attribute(:email, to_string(user.email))

    with {:ok, token} <- Confirmation.confirmation_token(strategy, changeset, user) do
      {sender, opts} = strategy.sender
      sender.send(user, token, opts)
    end
  end

  def resend(%User{}), do: :ok
end
