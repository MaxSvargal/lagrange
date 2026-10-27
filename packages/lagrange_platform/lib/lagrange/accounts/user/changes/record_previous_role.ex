defmodule Lagrange.Accounts.User.Changes.RecordPreviousRole do
  @moduledoc """
  Puts the role a user held before a grant or revocation into the audit
  event's metadata.

  `ash_events` records the new value among the changed attributes and nothing
  of the old one, so without this the log could say "curator" but not "was
  nobody", and a revocation would record only `nil`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.set_context(changeset, %{
      ash_events_metadata: %{
        previous_role: changeset.data.platform_role,
        email: to_string(changeset.data.email)
      }
    })
  end
end
