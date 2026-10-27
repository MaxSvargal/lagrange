defmodule Lagrange.Accounts.ApiToken.Changes.GenerateSecret do
  @moduledoc """
  Stores a fresh secret's prefix and hash, and returns the secret once in
  the result's `__metadata__.secret` (`accounts/FR-038`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Accounts.ApiToken.Secret

  @impl true
  def change(changeset, _opts, _context) do
    {secret, prefix} = Secret.mint()

    changeset
    |> Ash.Changeset.force_change_attribute(:prefix, prefix)
    |> Ash.Changeset.force_change_attribute(:secret_hash, Secret.hash(secret))
    |> Ash.Changeset.after_action(fn _changeset, token ->
      {:ok, Ash.Resource.put_metadata(token, :secret, secret)}
    end)
  end
end
