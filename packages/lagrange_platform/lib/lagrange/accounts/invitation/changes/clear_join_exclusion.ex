defmodule Lagrange.Accounts.Invitation.Changes.ClearJoinExclusion do
  @moduledoc """
  Lifts a withdrawal's exclusion when the person accepts an invitation back,
  so the exclusion is never a ban nobody can lift.

  Inside `accept`'s transaction and after the grant, so an acceptance that
  rolls back leaves the exclusion standing.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Accounts
  alias Lagrange.Accounts.User

  @impl true
  def change(changeset, _opts, %{actor: %User{id: user_id}}) do
    Ash.Changeset.after_action(changeset, fn _changeset, invitation ->
      with {:ok, exclusion} <-
             Accounts.join_exclusion_for(user_id, invitation.tenant_id,
               authorize?: false,
               not_found_error?: false
             ),
           :ok <- clear(exclusion) do
        {:ok, invitation}
      end
    end)
  end

  # No actor: `GrantMembership` refuses the acceptance itself.
  def change(changeset, _opts, _context), do: changeset

  defp clear(nil), do: :ok
  defp clear(exclusion), do: Accounts.clear_join_exclusion(exclusion, authorize?: false)
end
