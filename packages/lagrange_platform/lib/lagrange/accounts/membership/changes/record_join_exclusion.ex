defmodule Lagrange.Accounts.Membership.Changes.RecordJoinExclusion do
  @moduledoc """
  Remembers a withdrawal, so a verified domain does not offer the organization
  back to the person it just removed. Leaving counts too.

  Inside `withdraw`'s transaction, so the withdrawal never commits without it.
  `authorize?: false` because `Lagrange.Accounts.JoinExclusion` refuses every
  actor; the person and organization come off `changeset.data`. Accepting an
  invitation lifts it (`Lagrange.Accounts.Invitation.Changes.ClearJoinExclusion`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn changeset, membership ->
      %{user_id: user_id, tenant_id: tenant_id} = changeset.data

      case Lagrange.Accounts.record_join_exclusion(user_id, tenant_id, authorize?: false) do
        {:ok, _exclusion} -> {:ok, membership}
        {:error, error} -> {:error, error}
      end
    end)
  end
end
