defmodule Lagrange.Accounts.Invitation.Effects.SendInvitation do
  @moduledoc """
  The `:send_invitation` effect (`platform/FR-021`, `accounts/FR-023`): mails
  a committed invitation. An invitation accepted or superseded before the
  effect runs is not mailed.
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Resource.Effect

  alias Lagrange.Accounts.Invitation
  alias Lagrange.Accounts.Invitation.Senders.SendInvitationEmail

  @impl true
  def run(%{"id" => id}, _context) do
    case Ash.get(Invitation, id, authorize?: false) do
      {:ok, %Invitation{accepted_at: nil, superseded_by_id: nil} = invitation} ->
        SendInvitationEmail.deliver(invitation)

      {:ok, _settled} ->
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end
end
