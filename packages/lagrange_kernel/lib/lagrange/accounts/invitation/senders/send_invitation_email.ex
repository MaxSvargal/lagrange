defmodule Lagrange.Accounts.Invitation.Senders.SendInvitationEmail do
  @moduledoc """
  Delivers an invitation over the mail path the platform already has, in the
  language of the person who sent it.

  Builds the link with `Lagrange.Accounts.IdentityUrl`, not Phoenix's `url(~p"…")`:
  `:lagrange_kernel` has no endpoint and must not depend on a web app. `LagrangeWeb.InvitationController` serves
  `/invitations/:id`, where the invitee accepts.

  The invitation's id is the link's secret: a version-4 UUID, and the read
  policy also requires the acceptor to hold the invited address.

  Enqueues via `Lagrange.Accounts.IdentityMail.deliver_later/1`. Called by the
  `:send_invitation` effect (`platform/FR-021`), which retries a failed
  enqueue and records its error.
  """
  @moduledoc tier: :internal
  use Gettext, backend: Lagrange.Accounts.Gettext

  import Swoosh.Email

  alias Lagrange.Accounts.IdentityMail
  alias Lagrange.Accounts.IdentityUrl
  alias Lagrange.Accounts.Invitation
  alias Lagrange.Accounts.Invitation.Summary
  alias Lagrange.Accounts.Locale
  alias Lagrange.Accounts.MailLayout
  alias Lagrange.Accounts.User

  @doc """
  Mails `invitation` to the address it names.
  """
  @spec deliver(Invitation.t()) :: :ok | {:error, term()}
  def deliver(%Invitation{} = invitation) do
    url = IdentityUrl.absolute("/invitations/#{invitation.id}")
    %{organization: organization, inviter: inviter} = Summary.describe(invitation)
    locale = locale(invitation.invited_by_id)

    {subject, body, button} =
      Gettext.with_locale(Atom.to_string(locale), fn ->
        {subject_line(inviter, organization), body(inviter, organization, invitation.expires_at),
         button()}
      end)

    # No `from/2`: the worker applies `Lagrange.Mailer.Identity.from/0` at
    # delivery, so the identity is the one in force when the message is sent.
    new()
    |> to(to_string(invitation.email))
    |> subject(subject)
    |> MailLayout.put(locale, subject, body, {button, url})
    |> IdentityMail.deliver_later()
    |> case do
      {:ok, %Oban.Job{}} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp locale(nil), do: Locale.default()

  defp locale(user_id) do
    case Ash.get(User, user_id, authorize?: false) do
      {:ok, %User{locale: locale}} when not is_nil(locale) -> locale
      _unavailable -> Locale.default()
    end
  end

  defp subject_line(nil, organization),
    do: dgettext("mail", "You have been invited to %{organization}", organization: organization)

  defp subject_line(inviter, organization),
    do:
      dgettext("mail", "%{inviter} invited you to %{organization}",
        inviter: inviter,
        organization: organization
      )

  defp button, do: dgettext("mail", "Open the invitation")

  defp body(inviter, organization, expires_at) do
    expiry =
      dgettext("mail", "This invitation can be used once, and expires on %{expires_at}.",
        expires_at: readable(expires_at)
      )

    """
    <p>#{invited(inviter, organization)}</p>
    <p>#{expiry}</p>
    """
  end

  defp invited(nil, organization),
    do:
      dgettext("mail", "You have been invited to join <strong>%{organization}</strong>.",
        organization: MailLayout.escape(organization)
      )

  defp invited(inviter, organization),
    do:
      dgettext(
        "mail",
        "<strong>%{inviter}</strong> invited you to join <strong>%{organization}</strong>.",
        inviter: MailLayout.escape(inviter),
        organization: MailLayout.escape(organization)
      )

  defp readable(%DateTime{} = at) do
    dgettext("mail", "%{day} %{month} %{year} at %{time} UTC",
      day: at.day,
      month: Enum.at(months(), at.month - 1),
      year: at.year,
      time: Calendar.strftime(at, "%H:%M")
    )
  end

  defp months do
    [
      dpgettext("mail", "date", "January"),
      dpgettext("mail", "date", "February"),
      dpgettext("mail", "date", "March"),
      dpgettext("mail", "date", "April"),
      dpgettext("mail", "date", "May"),
      dpgettext("mail", "date", "June"),
      dpgettext("mail", "date", "July"),
      dpgettext("mail", "date", "August"),
      dpgettext("mail", "date", "September"),
      dpgettext("mail", "date", "October"),
      dpgettext("mail", "date", "November"),
      dpgettext("mail", "date", "December")
    ]
  end
end
