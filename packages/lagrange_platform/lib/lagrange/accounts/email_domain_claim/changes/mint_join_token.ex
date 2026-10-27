defmodule Lagrange.Accounts.EmailDomainClaim.Changes.MintJoinToken do
  @moduledoc """
  Gives a new claim its own token from `Lagrange.ChallengeToken`. A fresh value
  per row, so a record a previous claimant left in the zone proves nothing
  about the claim made after it.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.force_change_attribute(
      changeset,
      :verification_token,
      Lagrange.ChallengeToken.mint()
    )
  end
end
