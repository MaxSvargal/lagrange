defmodule Lagrange.Accounts.Invitation.Changes.RecordAuditSubject do
  @moduledoc """
  Puts the organization an invitation act concerns into the `ash_events`
  metadata of the event the action is about to write.

  `ash_events` builds an event from the action's inputs and changed attributes.
  `:accept` takes no input and changes only `accepted_at`, so without this the
  acceptance event would not say which organization the person joined.
  Metadata is the one place `ash_events` copies verbatim.

  Applied to every invitation action, so one field answers "which organization"
  regardless of action type (as in
  `Lagrange.Accounts.Membership.Changes.RecordAuditSubject`). `invited_email`
  rides along so the audit row says whose invitation it was; it is not a
  credential.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.set_context(changeset, %{
      ash_events_metadata: %{
        tenant_id: Ash.Changeset.get_attribute(changeset, :tenant_id),
        invited_email: to_string(Ash.Changeset.get_attribute(changeset, :email))
      }
    })
  end
end
