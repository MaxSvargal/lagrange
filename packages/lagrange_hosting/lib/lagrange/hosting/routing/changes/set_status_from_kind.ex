defmodule Lagrange.Hosting.Routing.Changes.SetStatusFromKind do
  @moduledoc """
  Writes `attach`'s `status` from the `kind` the caller supplied.

  Reads from the changeset rather than persisted data: `kind` is caller input
  on a create, so there is nothing yet in the database to read it from.

  Anything that is not `:derived` attaches as `:pending` rather than erroring:
  an unrecognised `kind` is a hostname whose provenance this can't vouch for,
  and `:pending` is the fail-closed state for that. `kind`'s own `one_of`
  constraint is what actually rejects an invalid value.
  """
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    status =
      case Ash.Changeset.get_attribute(changeset, :kind) do
        :derived -> :active
        _ -> :pending
      end

    Ash.Changeset.force_change_attribute(changeset, :status, status)
  end
end
