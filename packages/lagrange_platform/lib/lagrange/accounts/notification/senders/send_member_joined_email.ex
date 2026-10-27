defmodule Lagrange.Accounts.Notification.Senders.SendMemberJoinedEmail do
  @moduledoc """
  Mails one person that somebody accepted an invitation to their organization.

  The joining address is in the mail; that is no disclosure, since every member
  can already read the roster.

  The person who joined is not a recipient; the worker passes their id to
  `Lagrange.Accounts.Notification.recipients/4`'s `:except`.

  `:member_joined` names no project, so this sender links to
  `Mail.organization_notifications_url/0`.
  """
  @moduledoc tier: :internal
  import Swoosh.Email

  alias Lagrange.Accounts.MailLayout
  alias Lagrange.Accounts.Notification.Channel
  alias Lagrange.Accounts.Notification.Mail
  alias Lagrange.Accounts.User

  # The row the studio's organization settings draw for this
  # subject, in the organization catalogue's wording.
  @label "Someone joins"

  @typedoc """
  The facts this mail is built from: the organization, and the address that
  joined it.
  """
  @type facts :: %{
          required(:tenant_id) => Ash.UUID.t(),
          required(:member_email) => String.t()
        }

  @doc """
  Mails `recipient` about the new member `facts` names. Always returns `:ok`.
  """
  @spec deliver(User.t(), facts()) :: :ok
  def deliver(%User{} = recipient, facts) do
    %{tenant_id: tenant_id, member_email: member_email} = facts

    organization = Mail.organization_name(tenant_id)
    url = Mail.organization_notifications_url()

    locale = recipient.locale

    new()
    |> from(Mail.from_address())
    |> to(to_string(recipient.email))
    |> subject(subject(locale, organization, member_email))
    |> html_body(body(locale, organization, member_email, url))
    |> Mail.put_language(locale)
    |> Channel.deliver("member joined notification for #{member_email}",
      recipient: %{
        user_id: recipient.id,
        tenant_id: tenant_id,
        subject: :member_joined,
        subject_ref: nil
      }
    )
  end

  defp subject(:ru, organization, member_email),
    do: "#{member_email} присоединяется к #{organization}"

  defp subject(_en, organization, member_email), do: "#{member_email} joined #{organization}"

  defp body(:ru, organization, member_email, url) do
    """
    <p><strong>#{MailLayout.escape(member_email)}</strong> принимает приглашение и теперь состоит
    в <strong>#{MailLayout.escape(organization)}</strong>.</p>
    """ <> Mail.because(:ru, "Кто-то присоединяется", url)
  end

  defp body(_en, organization, member_email, url) do
    """
    <p><strong>#{MailLayout.escape(member_email)}</strong> accepted an invitation and is now a
    member of <strong>#{MailLayout.escape(organization)}</strong>.</p>
    """ <> Mail.because(:en, @label, url)
  end
end
