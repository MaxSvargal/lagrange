defmodule Lagrange.Tenancy.Changes.ExportBeforePurge do
  @moduledoc """
  Queues the organization's export in `finalize_offboarding`'s transaction,
  before the lifecycle withdraws its members, so the link reaches them
  (`tenancy/FR-032`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      case Lagrange.Tenancy.Export.before_purge(changeset.data.id) do
        :ok -> changeset
        {:error, reason} -> Ash.Changeset.add_error(changeset, reason)
      end
    end)
  end
end
