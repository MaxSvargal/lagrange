defmodule Lagrange.Accounts.Passkey.Changes.NotifyAdded do
  @moduledoc """
  Mails the account's address when a passkey is added (`accounts/FR-029`), so
  a passkey added from a session that was not the person's is seen. Enqueued
  in the action's transaction.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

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
    copy = copy(locale)

    new()
    |> to(to_string(user.email))
    |> subject(copy.subject)
    |> MailLayout.put(locale, copy.title, copy.body, {copy.button, url})
  end

  defp copy(:ru) do
    %{
      subject: "К вашему аккаунту добавлен ключ доступа",
      title: "Добавлен новый ключ доступа",
      button: "Открыть ключи доступа",
      body: """
      <p>Новый ключ доступа теперь может входить в ваш аккаунт.</p>
      <p>Если вы его не добавляли, удалите его и смените пароль.</p>
      """
    }
  end

  defp copy(_en) do
    %{
      subject: "A passkey was added to your account",
      title: "A new passkey was added",
      button: "Review passkeys",
      body: """
      <p>A new passkey can now sign in to your account.</p>
      <p>If you did not add it, remove it and change your password.</p>
      """
    }
  end
end
