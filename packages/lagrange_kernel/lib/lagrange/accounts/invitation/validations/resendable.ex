defmodule Lagrange.Accounts.Invitation.Validations.Resendable do
  @moduledoc """
  Only a pending invitation is resent: not
  accepted, not already replaced, not expired. Each refusal carries the same
  `Refused` reason acceptance would give, so a caller tells them apart the
  same way.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Accounts.Invitation.Refused

  @impl true
  def validate(%{data: invitation}, _opts, _context) do
    case reason(invitation) do
      nil -> :ok
      reason -> {:error, Refused.exception(reason: reason, invitation_id: invitation.id)}
    end
  end

  @doc "Why `invitation` cannot be resent, or `nil` when it is pending."
  @spec reason(Lagrange.Accounts.Invitation.t()) :: Refused.reason() | nil
  def reason(invitation) do
    cond do
      not is_nil(invitation.accepted_at) -> :already_accepted
      not is_nil(invitation.superseded_by_id) -> :superseded
      DateTime.compare(DateTime.utc_now(), invitation.expires_at) != :lt -> :expired
      true -> nil
    end
  end
end
