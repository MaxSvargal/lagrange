defmodule Lagrange.Passkeys.Changes.IssueChallenge do
  @moduledoc "Sets a new challenge's 32 random bytes and its expiry."
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> Ash.Changeset.force_change_attribute(:challenge, :crypto.strong_rand_bytes(32))
    |> Ash.Changeset.force_change_attribute(
      :expires_at,
      DateTime.add(DateTime.utc_now(), Lagrange.Passkeys.Challenges.lifetime_seconds(), :second)
    )
  end
end
