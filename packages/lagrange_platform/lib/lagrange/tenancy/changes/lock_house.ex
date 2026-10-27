defmodule Lagrange.Tenancy.Changes.LockHouse do
  @moduledoc """
  Serialises `:provision_house` callers with a transaction-scoped advisory lock.

  The upsert's `ON CONFLICT` covers only the house index, so two racing callers
  would collide on the name index. With the lock, the second insert runs after
  the first commits and its upsert returns the house row.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  # Fixed, not configured: changing it lets running nodes stop excluding each other.
  @namespace 0x4158_4E20

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      Lagrange.AdvisoryLock.lock!(@namespace, "house tenant")
      changeset
    end)
  end
end
