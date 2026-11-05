defmodule Lagrange.Accounts.User.Senders.SendNewUserConfirmationEmail do
  @moduledoc """
  Sends an email for a new user to confirm their email address.
  """
  @moduledoc tier: :internal

  use AshAuthentication.Sender
  use Gettext, backend: Lagrange.Accounts.Gettext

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
    # `IdentityUrl`, not `url(~p"...")`: `:lagrange_kernel` has no Phoenix endpoint.
    url = IdentityUrl.absolute("/confirm_new_user/#{URI.encode(to_string(token))}")
    hand_to_registrant(user, url, opts)
    locale = Locale.current(user.locale)
    copy = Gettext.with_locale(Atom.to_string(locale), fn -> copy(opts) end)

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
         Lagrange.Config.get_env(:lagrange_kernel, :confirmation_link_on_screen, false) == true do
      ConfirmationLinkHandoff.hold(to_string(user.email), url)
    end
  end

  # `:identity_link` means an OAuth2/OIDC sign-in matching this account's email
  # asks to be linked. Confirming grants that login access, so the copy says
  # plainly who is asking.
  defp copy(opts) do
    case opts[:confirmation_type] do
      :identity_link ->
        provider = opts[:provider]

        %{
          subject: dgettext("mail", "Confirm linking your %{provider} login", provider: provider),
          title: dgettext("mail", "Link your %{provider} login", provider: provider),
          button: dgettext("mail", "Confirm linking"),
          body:
            dgettext(
              "mail",
              """
              <p>Someone signed in with %{provider} using your
              email address and wants to link it to your account.</p>
              <p>If this was you, confirm here. If it wasn't you, ignore this email -
              nothing has changed.</p>
              """,
              provider: Layout.escape(provider)
            )
        }

      _ ->
        %{
          subject: dgettext("mail", "Confirm your email address"),
          title: dgettext("mail", "Confirm your email address"),
          button: dgettext("mail", "Confirm address"),
          body:
            dgettext("mail", """
            <p>Thanks for signing up. Confirm that this address is yours and your
            account is ready to use.</p>
            <p>If you did not create an account, ignore this email.</p>
            """)
        }
    end
  end
end
