defmodule Axonn.Accounts.User.Senders.SendPasswordResetEmail do
  @moduledoc """
  Sends a password reset email
  """

  use AshAuthentication.Sender

  import Swoosh.Email

  alias Axonn.Accounts.IdentityMail
  alias Axonn.Accounts.IdentityUrl

  # `IdentityMail.deliver_later/1`, never `Mailer.deliver!/1`: this runs inside
  # the transaction, where a failing mailer would roll the account back.
  # No `from/2`: the worker applies `Axonn.Mailer.Identity.from/0` at delivery.
  @impl true
  def send(user, token, _) do
    user
    |> build(token)
    |> IdentityMail.deliver_later()

    :ok
  end

  @doc """
  The message itself, without a delivery decision.

  Public because `Axonn.Accounts.PasswordReset` sends the same email
  synchronously, and the two paths must not drift apart.
  """
  @spec build(struct(), String.t()) :: Swoosh.Email.t()
  def build(user, token) do
    new()
    |> to(to_string(user.email))
    |> subject("Reset your password")
    |> html_body(body(token: token))
  end

  # `IdentityUrl`, not `url(~p"...")`: `:axonn` has no Phoenix endpoint.
  defp body(params) do
    url = IdentityUrl.absolute("/password-reset/#{URI.encode(to_string(params[:token]))}")

    """
    <p>Click this link to reset your password:</p>
    <p><a href="#{url}">#{url}</a></p>
    """
  end
end
