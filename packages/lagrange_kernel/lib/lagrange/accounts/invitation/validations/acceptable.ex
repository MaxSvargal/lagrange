defmodule Lagrange.Accounts.Invitation.Validations.Acceptable do
  @moduledoc """
  The acceptance refusals, in one place and in a stated order.

  One validation rather than several, because Ash accumulates every
  validation's errors and the caller should get exactly one reason. The first
  match wins:

    1. `:already_accepted` — the fact a person is most likely asking about.
    2. `:superseded` — before `:expired` (also true of it), because "there is
       a newer link" is the answer that helps.
    3. `:expired`.
    4. the organization's state.

  This is the message, not the arbiter: it races, and the database decides in
  `Lagrange.Accounts.Invitation.Changes.ArbitrateSingleUse`. This check gives the
  ordinary second attempt its reason cheaply, without a rolled-back transaction.

  The organization is checked through `Lagrange.Scope.for_tenant/2`, discarding
  the scope, so the refusal reuses its state-to-reason mapping instead of a
  copy that could drift.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Accounts.Invitation.Refused
  alias Lagrange.Scope

  @impl true
  def validate(changeset, _opts, _context) do
    invitation = changeset.data

    cond do
      not is_nil(invitation.accepted_at) -> refuse(invitation, :already_accepted)
      superseded?(invitation) -> refuse(invitation, :superseded)
      expired?(invitation) -> refuse(invitation, :expired)
      true -> organization_active(invitation)
    end
  end

  defp superseded?(invitation), do: not is_nil(Map.get(invitation, :superseded_by_id))

  defp expired?(%{expires_at: nil}), do: false

  defp expired?(%{expires_at: expires_at}) do
    DateTime.compare(DateTime.utc_now(), expires_at) != :lt
  end

  defp organization_active(invitation) do
    case Scope.for_tenant(invitation.tenant_id) do
      {:ok, _scope} -> :ok
      {:error, reason} -> refuse(invitation, reason)
    end
  end

  defp refuse(invitation, reason) do
    {:error, Refused.exception(reason: reason, invitation_id: invitation.id)}
  end
end
