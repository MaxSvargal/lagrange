defmodule Lagrange.Accounts.Passkey.Changes.NotifyAdded do
  @moduledoc """
  Mails the account's address when a passkey is added (`accounts/FR-029`), so
  a passkey added from a session that was not the person's is seen. Enqueued
  in the action's transaction.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change
  use Gettext, backend: Lagrange.Accounts.Gettext

  import Swoosh.Email

  alias Lagrange.Accounts.IdentityMail
  alias Lagrange.Accounts.IdentityUrl
  alias Lagrange.Accounts.Locale
  alias Lagrange.Accounts.MailLayout

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, passkey ->
      with {:ok, user} <- Ash.get(Lagrange.Accounts.User, passkey.user_id, authorize?: false),
           {:ok, _job} <- user |> build() |> IdentityMail.deliver_later() do
        {:ok, passkey}
      end
    end)
  end

  @doc "The notice sent to `user`."
  @spec build(struct()) :: Swoosh.Email.t()
  def build(user) do
    url = IdentityUrl.absolute("/account/passkeys")
    locale = Locale.current(user.locale)
    copy = Gettext.with_locale(Atom.to_string(locale), &copy/0)

    new()
    |> to(to_string(user.email))
    |> subject(copy.subject)
    |> MailLayout.put(locale, copy.title, copy.body, {copy.button, url})
  end

  defp copy do
    %{
      subject: dgettext("mail", "A passkey was added to your account"),
      title: dgettext("mail", "A new passkey was added"),
      button: dgettext("mail", "Review passkeys"),
      body:
        dgettext("mail", """
        <p>A new passkey can now sign in to your account.</p>
        <p>If you did not add it, remove it and change your password.</p>
        """)
    }
  end
end
