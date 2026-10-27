defmodule Lagrange.Engine.RunEvent.Changes.Compact do
  @moduledoc "`RunEvent :compact`'s payload, from `Lagrange.Engine.RunEvent.Compaction` (`agents/FR-431`)."
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.RunEvent.Compaction

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.force_change_attribute(
      changeset,
      :payload,
      Compaction.payload(changeset.data)
    )
  end
end
