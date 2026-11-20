defmodule Lagrange.Webhooks.Changes.RotateSecret do
  @moduledoc """
  Keeps the current secret as the previous one for the overlap
  (`webhooks/FR-001`). The stored ciphertext names the `secret` column, so
  the secret is revealed and sealed again for `previous_secret`
  (`webhooks/FR-007`); `GenerateSecret` then sets the new one.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Lagrange.Resource.Secrets

  @impl true
  def change(changeset, _opts, _context) do
    expires = DateTime.add(DateTime.utc_now(), Lagrange.Webhooks.Endpoint.overlap_seconds())
    previous = Lagrange.Resource.Secrets.reveal!(changeset.data, :secret)

    changeset
    |> Ash.Changeset.force_change_attribute(:previous_secret, previous)
    |> Ash.Changeset.force_change_attribute(:previous_secret_expires_at, expires)
  end
end
