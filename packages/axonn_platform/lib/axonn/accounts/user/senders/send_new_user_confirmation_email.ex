defmodule Axonn.Accounts.User.Senders.SendNewUserConfirmationEmail do
  @moduledoc """
  Sends an email for a new user to confirm their email address.
  """

  use AshAuthentication.Sender

  import Swoosh.Email

  alias Axonn.Accounts.ConfirmationLinkHandoff
  alias Axonn.Accounts.IdentityMail
  alias Axonn.Accounts.IdentityUrl

  # `IdentityMail.deliver_later/1`, never `Mailer.deliver!/1`: this runs inside
  # the transaction, where a failing mailer would roll the account back.
  # No `from/2`: the worker applies `Axonn.Mailer.Identity.from/0` at delivery.
  @impl true
  def send(user, token, opts) do
    # `IdentityUrl`, not `url(~p"...")`: `:axonn` has no Phoenix endpoint.
    url = IdentityUrl.absolute("/confirm_new_user/#{URI.encode(to_string(token))}")
    hand_to_registrant(user, url, opts)

    new()
    |> to(to_string(user.email))
    |> subject(subject(opts))
    |> html_body(body(url, opts))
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
         Axonn.Config.get_env(:axonn, :confirmation_link_on_screen, false) == true do
      ConfirmationLinkHandoff.hold(to_string(user.email), url)
    end
  end

  # `:identity_link` means an OAuth2/OIDC sign-in matching this account's email
  # asks to be linked. Confirming grants that login access, so the copy says
  # plainly who is asking.
  defp subject(opts) do
    case opts[:confirmation_type] do
      :identity_link -> "Confirm linking your #{opts[:provider]} login"
      _ -> "Confirm your email address"
    end
  end

  defp body(url, opts) do
    case opts[:confirmation_type] do
      :identity_link ->
        """
        <p>Someone signed in with #{opts[:provider]} using your email address
        and wants to link it to your account.</p>
        <p>If this was you, confirm here: <a href="#{url}">#{url}</a></p>
        <p>If it wasn't you, ignore this email - nothing has changed.</p>
        """

      _ ->
        """
        <p>Click this link to confirm your email:</p>
        <p><a href="#{url}">#{url}</a></p>
        """
    end
  end
end
