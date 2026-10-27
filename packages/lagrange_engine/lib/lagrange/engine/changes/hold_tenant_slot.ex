defmodule Lagrange.Engine.Changes.HoldTenantSlot do
  @moduledoc """
  Records whether a starting or resuming run holds a tenant slot: its
  pipeline's `holds_tenant_slot?` (`agents/FR-397`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Pipelines

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.force_change_attribute(
      changeset,
      :holds_tenant_slot?,
      Pipelines.holds_tenant_slot?(changeset.data)
    )
  end
end
