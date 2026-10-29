defmodule Lagrange.Accounts.Membership.Changes.AttributeGrantToActor do
  @moduledoc """
  Records which member caused a grant, when the actor is one.

  Not `relate_actor(:granted_by)`: some actors are not an
  `Lagrange.Accounts.User` (platform lifecycle work runs as a bare
  `platform_admin?` map, and the studio uses a sandbox actor), and
  relating one would violate the foreign key and fail the grant.

  So the attribution is written only for a user actor and left `nil`
  otherwise, meaning "granted by the platform". A founding grant names its
  founder and an invitation acceptance names the accepter. `ash_events`
  decides whether to persist an actor the same way.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Accounts.User

  @impl true
  def change(changeset, _opts, %{actor: %User{id: id}}) do
    Ash.Changeset.force_change_attribute(changeset, :granted_by_id, id)
  end

  def change(changeset, _opts, _context), do: changeset
end
