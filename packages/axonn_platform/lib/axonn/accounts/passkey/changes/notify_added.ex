defmodule Axonn.Accounts.Passkey.Changes.NotifyAdded do
  @moduledoc """
  Mails the account's address when a passkey is added (`accounts/FR-029`), so
  a passkey added from a session that was not the person's is seen. Enqueued
  in the action's transaction.
  """
  use Ash.Resource.Change

  import Swoosh.Email

  alias Axonn.Accounts.IdentityMail
  alias Axonn.Accounts.IdentityUrl

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, passkey ->
      with {:ok, user} <- Ash.get(Axonn.Accounts.User, passkey.user_id, authorize?: false),
           {:ok, _job} <- user |> build() |> IdentityMail.deliver_later() do
        {:ok, passkey}
      end
    end)
  end

  @doc "The notice sent to `user`."
  @spec build(struct()) :: Swoosh.Email.t()
  def build(user) do
    url = IdentityUrl.absolute("/account/passkeys")

    new()
    |> to(to_string(user.email))
    |> subject("A passkey was added to your account")
    |> html_body("""
    <p>A new passkey can now sign in to your account.</p>
    <p>If you did not add it, remove it at <a href="#{url}">#{url}</a> and change your password.</p>
    """)
  end
end
