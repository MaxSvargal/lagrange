defmodule Lagrange.Accounts.Invitation.Changes.AttributeIssueToActor do
  @moduledoc """
  Records which member issued an invitation, when the actor is one.

  Not `relate_actor(:invited_by)`: platform work runs as a bare map, not an
  `Lagrange.Accounts.User`, and relating it would violate the foreign key (as in
  `Lagrange.Accounts.Membership.Changes.AttributeGrantToActor`). `nil` means
  "issued by the platform".

  `invited_by_id` is a record, never a dependency: acceptance does not read it,
  so the invitation outlives its issuer's membership.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Accounts.User

  @impl true
  def change(changeset, _opts, %{actor: %User{id: id}}) do
    Ash.Changeset.force_change_attribute(changeset, :invited_by_id, id)
  end

  def change(changeset, _opts, _context), do: changeset
end
