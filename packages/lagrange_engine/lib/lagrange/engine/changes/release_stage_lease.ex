defmodule Lagrange.Engine.Changes.ReleaseStageLease do
  @moduledoc """
  Clears the run's stage lease as the run ends.

  In `Lagrange.Engine.Run`'s terminal tail. A terminal run holding a lease
  would be found by `:lapsed_stages` once the lease ran out and resumed: a
  stage started on a run that has already ended.

  Atomic: two columns set to nil, with nothing read.

  ⚠️ An atomic set, never a changed attribute: Ash skips an attribute equal
  to the loaded value, and a run loaded before the take reads nil.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> Ash.Changeset.atomic_update(:stage_lease_holder, nil)
    |> Ash.Changeset.atomic_update(:stage_lease_expires_at, nil)
  end

  @impl true
  def atomic(_changeset, _opts, _context) do
    {:atomic, %{stage_lease_holder: nil, stage_lease_expires_at: nil}}
  end
end
