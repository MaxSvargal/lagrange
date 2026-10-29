defmodule Lagrange.Assets.Changes.DeriveKey do
  @moduledoc """
  Fixes the row's identity and derives its object key from that identity and
  the tenant, inside the action, via `Lagrange.Storage.Objects.key/1`.

  `key` is neither an argument nor an accepted attribute: a caller must not be
  able to supply, influence or reuse a key.

  The id is forced here rather than left to the attribute default, because a
  key derived from a `nil` id would be shared by every asset in the tenant,
  each upload silently overwriting the last.

  A refusal from `Objects.key/1` is added to the changeset unchanged.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Storage.Objects

  @impl true
  def change(changeset, _opts, _context) do
    id = Ash.Changeset.get_attribute(changeset, :id) || Ash.UUIDv7.generate()
    changeset = Ash.Changeset.force_change_attribute(changeset, :id, id)

    case Objects.key(%{
           tenant_id: Ash.Changeset.get_attribute(changeset, :tenant_id),
           id: id
         }) do
      {:ok, key} ->
        Ash.Changeset.force_change_attribute(changeset, :key, key)

      {:error, reason} ->
        Ash.Changeset.add_error(changeset, field: :key, message: inspect(reason))
    end
  end
end
