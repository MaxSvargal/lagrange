defmodule Lagrange.Accounts.Membership.Changes.RecordAuditSubject do
  @moduledoc """
  Puts the grant's **subject** — which user, in which organization — into the
  `ash_events` metadata of the event the action is about to write.

  `ash_events` derives an event's `data` from inputs and attribute changes. A
  hard destroy like `:withdraw` has neither, so without this the event would
  carry only the deleted row's id and the organization would be unrecoverable.

  Applied to both actions so one field answers "which organization" for every
  membership event. `Ash.Changeset.get_attribute/2` reads the new value or the
  loaded one, which is correct for both.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.set_context(changeset, %{
      ash_events_metadata: %{
        tenant_id: Ash.Changeset.get_attribute(changeset, :tenant_id),
        member_user_id: Ash.Changeset.get_attribute(changeset, :user_id)
      }
    })
  end
end
