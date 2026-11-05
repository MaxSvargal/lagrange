defmodule Lagrange.Accounts.User.Senders.SendPasswordResetEmail do
  @moduledoc """
  Sends a password reset email
  """
  @moduledoc tier: :internal

  use AshAuthentication.Sender
  use Gettext, backend: Lagrange.Accounts.Gettext

  import Swoosh.Email

  alias Lagrange.Accounts.IdentityMail
  alias Lagrange.Accounts.IdentityUrl
  alias Lagrange.Accounts.Locale
  alias Lagrange.Accounts.MailLayout, as: Layout

  # `IdentityMail.deliver_later/1`, never `Mailer.deliver!/1`: this runs inside
  # the transaction, where a failing mailer would roll the account back.
  # No `from/2`: the worker applies `Lagrange.Mailer.Identity.from/0` at delivery.
  @impl true
  def send(user, token, _) do
    user
    |> build(token, Locale.current(user.locale))
    |> IdentityMail.deliver_later()

    :ok
  end

  @doc """
  The message itself, in `locale`, without a delivery decision.

  Public because `Lagrange.Accounts.PasswordReset` sends the same email, and the
  two paths must not drift apart.
  """
  @spec build(struct(), String.t(), Locale.t()) :: Swoosh.Email.t()
  def build(user, token, locale \\ Locale.default()) do
    # `IdentityUrl`, not `url(~p"...")`: `:lagrange_kernel` has no Phoenix endpoint.
    url = IdentityUrl.absolute("/password-reset/#{URI.encode(to_string(token))}")
    copy = Gettext.with_locale(Atom.to_string(locale), &copy/0)

    new()
    |> to(to_string(user.email))
    |> subject(copy.subject)
    |> Layout.put(locale, copy.title, copy.body, {copy.button, url})
  end

  defp copy do
    %{
      subject: dpgettext("mail", "subject", "Reset your password"),
      title: dgettext("mail", "Reset your password"),
      button: dgettext("mail", "Reset password"),
      body:
        dgettext("mail", """
        <p>We received a request to reset the password for your account. Press the
        button below to choose a new one.</p>
        <p>If you did not ask for this, ignore this email: your password stays as
        it is.</p>
        """)
    }
  end
end
