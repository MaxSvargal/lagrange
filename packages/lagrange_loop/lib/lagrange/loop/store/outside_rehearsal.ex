defmodule Lagrange.Loop.Store.OutsideRehearsal do
  @moduledoc """
  Refuses a row whose repository root is a rehearsal's scratch repository
  unless it is written inside the rehearsal sandbox, so a rehearsal run never
  reaches the host's loop database (`coding-loop/FR-378`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Loop.Rehearsal

  @impl true
  def validate(changeset, _opts, _context) do
    root = Ash.Changeset.get_attribute(changeset, :repo_root)

    if Rehearsal.scratch?(root) and not Rehearsal.sandboxed?(),
      do:
        {:error,
         field: :repo_root,
         message:
           "#{root} is a rehearsal's scratch repository: its runs are written only inside the rehearsal sandbox, never to the loop's database"},
      else: :ok
  end
end
