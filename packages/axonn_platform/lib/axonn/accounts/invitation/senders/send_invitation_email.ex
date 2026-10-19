defmodule Axonn.Accounts.Invitation.Senders.SendInvitationEmail do
  @moduledoc """
  Delivers an invitation over the mail path the platform already has.

  Builds the link with `Axonn.Accounts.IdentityUrl`, not Phoenix's `url(~p"…")`:
  `:axonn` has no endpoint and must not depend on `:axonn_web`. No route serves
  `/invitations/:id`, where the invitee accepts.

  The invitation's id is the link's secret: a version-4 UUID, and the read
  policy also requires the acceptor to hold the invited address.

  Enqueues via `Axonn.Accounts.IdentityMail.deliver_later/1`. Called by the
  `:send_invitation` effect (`platform/FR-021`), which retries a failed
  enqueue and records its error.
  """
  import Swoosh.Email

  alias Axonn.Accounts.IdentityMail
  alias Axonn.Accounts.IdentityUrl
  alias Axonn.Accounts.Invitation
  alias Axonn.Accounts.User
  alias Axonn.Tenancy.Tenant

  @doc """
  Mails `invitation` to the address it names.
  """
  @spec deliver(Invitation.t()) :: :ok | {:error, term()}
  def deliver(%Invitation{} = invitation) do
    url = IdentityUrl.absolute("/invitations/#{invitation.id}")
    organization = organization_name(invitation.tenant_id)
    inviter = inviter(invitation.invited_by_id)

    # No `from/2`: the worker applies `Axonn.Mailer.Identity.from/0` at
    # delivery, so the identity is the one in force when the message is sent.
    new()
    |> to(to_string(invitation.email))
    |> subject(subject_line(inviter, organization))
    |> html_body(body(inviter, organization, url, invitation.expires_at))
    |> IdentityMail.deliver_later()
    |> case do
      {:ok, %Oban.Job{}} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  # `authorize?: false`: an organization's name is a platform fact, and the
  # recipient may have no account to authorize against.
  defp organization_name(tenant_id) do
    case Ash.get(Tenant, tenant_id, authorize?: false) do
      {:ok, %Tenant{name: name}} -> name
      _unavailable -> "an organization on #{Axonn.Product.Declaration.identity().name}"
    end
  end

  defp inviter(nil), do: nil

  defp inviter(user_id) do
    case Ash.get(User, user_id, authorize?: false) do
      {:ok, %User{email: email}} -> to_string(email)
      _unavailable -> nil
    end
  end

  defp subject_line(nil, organization), do: "You have been invited to #{organization}"
  defp subject_line(inviter, organization), do: "#{inviter} invited you to #{organization}"

  defp body(inviter, organization, url, expires_at) do
    """
    <p>#{invited(inviter, organization)}</p>
    <p><a href="#{url}">Open the invitation</a></p>
    <p>Or paste this address into your browser: #{url}</p>
    <p>This invitation can be used once, and expires on #{readable(expires_at)}.</p>
    """
  end

  defp invited(nil, organization),
    do: "You have been invited to join <strong>#{escape(organization)}</strong>."

  defp invited(inviter, organization),
    do:
      "<strong>#{escape(inviter)}</strong> invited you to join " <>
        "<strong>#{escape(organization)}</strong>."

  defp readable(%DateTime{} = at), do: Calendar.strftime(at, "%-d %B %Y at %H:%M UTC")

  defp escape(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
  end
end
