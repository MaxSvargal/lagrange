defmodule Lagrange.Webhooks.Changes.RotateSecret do
  @moduledoc "Keeps the old secret for the overlap and sets a new one (`webhooks/FR-001`)."
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    expires = DateTime.add(DateTime.utc_now(), Lagrange.Webhooks.Endpoint.overlap_seconds())

    changeset
    |> Ash.Changeset.force_change_attribute(:previous_secret, changeset.data.secret)
    |> Ash.Changeset.force_change_attribute(:previous_secret_expires_at, expires)
    |> Ash.Changeset.force_change_attribute(:secret, Lagrange.Webhooks.Signature.generate())
  end
end
