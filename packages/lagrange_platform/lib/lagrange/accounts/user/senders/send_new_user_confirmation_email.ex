defmodule Lagrange.Accounts.User.Senders.SendNewUserConfirmationEmail do
  @moduledoc """
  Sends an email for a new user to confirm their email address.
  """
  @moduledoc tier: :internal

  use AshAuthentication.Sender

  import Swoosh.Email

  alias Lagrange.Accounts.ConfirmationLinkHandoff
  alias Lagrange.Accounts.IdentityMail
  alias Lagrange.Accounts.IdentityUrl
  alias Lagrange.Accounts.Locale
  alias Lagrange.Accounts.MailLayout, as: Layout

  # `IdentityMail.deliver_later/1`, never `Mailer.deliver!/1`: this runs inside
  # the transaction, where a failing mailer would roll the account back.
  # No `from/2`: the worker applies `Lagrange.Mailer.Identity.from/0` at delivery.
  @impl true
  def send(user, token, opts) do
    # `IdentityUrl`, not `url(~p"...")`: `:lagrange_platform` has no Phoenix endpoint.
    url = IdentityUrl.absolute("/confirm_new_user/#{URI.encode(to_string(token))}")
    hand_to_registrant(user, url, opts)
    locale = Locale.current(user.locale)
    copy = copy(locale, opts)

    new()
    |> to(to_string(user.email))
    |> subject(copy.subject)
    |> Layout.put(locale, copy.title, copy.body, {copy.button, url})
    |> IdentityMail.deliver_later()

    :ok
  end

  # With the flag on, the link is also held for the surface that registered
  # (see `ConfirmationLinkHandoff`). The flag is read at call time.
  #
  # Never for `:identity_link`: that request comes from whoever signed in with
  # a provider claiming this address, and showing them the link would hand
  # them the account.
  defp hand_to_registrant(user, url, opts) do
    if opts[:confirmation_type] != :identity_link and
         Lagrange.Config.get_env(:lagrange_platform, :confirmation_link_on_screen, false) == true do
      ConfirmationLinkHandoff.hold(to_string(user.email), url)
    end
  end

  # `:identity_link` means an OAuth2/OIDC sign-in matching this account's email
  # asks to be linked. Confirming grants that login access, so the copy says
  # plainly who is asking.
  defp copy(:ru, opts) do
    case opts[:confirmation_type] do
      :identity_link ->
        %{
          subject: "Подтвердите привязку входа через #{opts[:provider]}",
          title: "Привязка входа через #{opts[:provider]}",
          button: "Подтвердить привязку",
          body: """
          <p>Кто-то вошёл через #{Layout.escape(opts[:provider])} с вашим адресом
          почты и хочет привязать этот вход к вашему аккаунту.</p>
          <p>Если это были вы, подтвердите привязку. Если нет, проигнорируйте
          письмо: ничего не изменится.</p>
          """
        }

      _ ->
        %{
          subject: "Подтвердите адрес почты",
          title: "Подтвердите адрес почты",
          button: "Подтвердить адрес",
          body: """
          <p>Спасибо за регистрацию. Подтвердите, что это ваш адрес, и аккаунт
          будет готов к работе.</p>
          <p>Если вы не создавали аккаунт, проигнорируйте это письмо.</p>
          """
        }
    end
  end

  defp copy(_en, opts) do
    case opts[:confirmation_type] do
      :identity_link ->
        %{
          subject: "Confirm linking your #{opts[:provider]} login",
          title: "Link your #{opts[:provider]} login",
          button: "Confirm linking",
          body: """
          <p>Someone signed in with #{Layout.escape(opts[:provider])} using your
          email address and wants to link it to your account.</p>
          <p>If this was you, confirm here. If it wasn't you, ignore this email -
          nothing has changed.</p>
          """
        }

      _ ->
        %{
          subject: "Confirm your email address",
          title: "Confirm your email address",
          button: "Confirm address",
          body: """
          <p>Thanks for signing up. Confirm that this address is yours and your
          account is ready to use.</p>
          <p>If you did not create an account, ignore this email.</p>
          """
        }
    end
  end
end
