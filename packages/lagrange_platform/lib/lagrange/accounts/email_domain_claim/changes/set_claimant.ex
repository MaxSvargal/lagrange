defmodule Lagrange.Accounts.EmailDomainClaim.Changes.SetClaimant do
  @moduledoc """
  Records the acting member as the claimant. Never accepted as input: the
  claim's rule is that the domain is the *claimant's own*, and a caller-chosen
  claimant would let the rule be checked against somebody else's address.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, %{actor: %Lagrange.Accounts.User{id: id}}) do
    Ash.Changeset.force_change_attribute(changeset, :claimed_by_id, id)
  end

  def change(changeset, _opts, _context), do: changeset
end
