defmodule Lagrange.Accounts.Membership.Changes.TellAuthority do
  @moduledoc """
  Tells the product's authority of a grant inside the grant's transaction
  (`accounts/FR-058`): an answer other than `:ok`, or a raise, rolls the
  grant back. The way in is the changeset's `granted_via` context
  (`:creation`, `:invitation` or `:domain`), `:platform` when the caller
  names none.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Accounts.Authority

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn changeset, membership ->
      via = Map.get(changeset.context, :granted_via, :platform)

      case Authority.granted(membership, via, changeset) do
        :ok ->
          {:ok, membership}

        _refused ->
          {:error,
           Ash.Error.Changes.InvalidChanges.exception(
             message: "the membership could not be granted"
           )}
      end
    end)
  end
end
