defmodule Lagrange.Accounts.Invitation.Senders.SendInvitationEmail do
  @moduledoc """
  Delivers an invitation over the mail path the platform already has, in the
  language of the person who sent it.

  Builds the link with `Lagrange.Accounts.IdentityUrl`, not Phoenix's `url(~p"…")`:
  `:lagrange_platform` has no endpoint and must not depend on a web app. `LagrangeWeb.InvitationController` serves
  `/invitations/:id`, where the invitee accepts.

  The invitation's id is the link's secret: a version-4 UUID, and the read
  policy also requires the acceptor to hold the invited address.

  Enqueues via `Lagrange.Accounts.IdentityMail.deliver_later/1`. Called by the
  `:send_invitation` effect (`platform/FR-021`), which retries a failed
  enqueue and records its error.
  """
  @moduledoc tier: :internal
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
    subject = subject_line(locale, inviter, organization)

    # No `from/2`: the worker applies `Lagrange.Mailer.Identity.from/0` at
    # delivery, so the identity is the one in force when the message is sent.
    new()
    |> to(to_string(invitation.email))
    |> subject(subject)
    |> MailLayout.put(
      locale,
      subject,
      body(locale, inviter, organization, invitation.expires_at),
      {button(locale), url}
    )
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

  defp subject_line(:ru, nil, organization), do: "Вас пригласили в #{organization}"
  defp subject_line(:ru, inviter, organization), do: "#{inviter} приглашает вас в #{organization}"
  defp subject_line(_en, nil, organization), do: "You have been invited to #{organization}"
  defp subject_line(_en, inviter, organization), do: "#{inviter} invited you to #{organization}"

  defp button(:ru), do: "Открыть приглашение"
  defp button(_en), do: "Open the invitation"

  defp body(:ru, inviter, organization, expires_at) do
    """
    <p>#{invited(:ru, inviter, organization)}</p>
    <p>Приглашением можно воспользоваться один раз, оно действует до #{readable(:ru, expires_at)}.</p>
    """
  end

  defp body(_en, inviter, organization, expires_at) do
    """
    <p>#{invited(:en, inviter, organization)}</p>
    <p>This invitation can be used once, and expires on #{readable(:en, expires_at)}.</p>
    """
  end

  defp invited(:ru, nil, organization),
    do: "Вас пригласили в <strong>#{MailLayout.escape(organization)}</strong>."

  defp invited(:ru, inviter, organization),
    do:
      "<strong>#{MailLayout.escape(inviter)}</strong> приглашает вас в " <>
        "<strong>#{MailLayout.escape(organization)}</strong>."

  defp invited(_en, nil, organization),
    do: "You have been invited to join <strong>#{MailLayout.escape(organization)}</strong>."

  defp invited(_en, inviter, organization),
    do:
      "<strong>#{MailLayout.escape(inviter)}</strong> invited you to join " <>
        "<strong>#{MailLayout.escape(organization)}</strong>."

  @ru_months ~w(января февраля марта апреля мая июня июля августа сентября октября ноября декабря)

  defp readable(:ru, %DateTime{} = at),
    do:
      "#{at.day} #{Enum.at(@ru_months, at.month - 1)} #{at.year} " <>
        Calendar.strftime(at, "%H:%M UTC")

  defp readable(_en, %DateTime{} = at), do: Calendar.strftime(at, "%-d %B %Y at %H:%M UTC")
end
