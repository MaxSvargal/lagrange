defmodule Lagrange.Accounts.Membership.Changes.EndBoundSessions do
  @moduledoc """
  Ends the person's sessions bound to the organization a withdrawal leaves,
  in the withdrawal's transaction (`accounts/FR-073`): their rows leave the
  organization's live list and each end is told with the reason
  `:membership_withdrawn`. The person's token, and their sessions in other
  organizations, stay; open pages leave on the membership broadcast.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Accounts.BoundSessions

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, membership ->
      BoundSessions.withdrawn(membership.user_id, membership.tenant_id)
      {:ok, membership}
    end)
  end
end
