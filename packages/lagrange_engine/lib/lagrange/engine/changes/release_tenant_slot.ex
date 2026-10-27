defmodule Lagrange.Engine.Changes.ReleaseTenantSlot do
  @moduledoc """
  Gives back the tenant slot a run was holding, as part of the transition that
  stops it holding one.

  Attached to the five transitions that end or park a run, so releasing the slot
  is a property of those transitions rather than of each caller.

  ⚠️ A leaked slot is invisible: it shrinks the tenant's capacity by one for good,
  and the symptom names neither the run nor the path that leaked it.

  `Run.holds_tenant_slot?` decides, not the source state, and is cleared in
  the same update.

  The flag is re-read `FOR UPDATE` inside the action's transaction, not taken
  from the struct in hand. A park and a cancel that both read the run while it
  held its slot would otherwise each decrement. The second writer waits, reads
  `false`, and transitions without touching the counter.

  A failed decrement does NOT fail the transition, unlike
  `EmitTerminalEvent`. A missing terminal event is unrecoverable; a counter one
  too high is drift that `Lagrange.Engine.Workers.RunReconcileWorker` recomputes
  from the flags. It is logged.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Query

  alias Lagrange.Engine.Admission
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Changes.Release

  @impl true
  def change(changeset, _opts, _context) do
    # ⚠️ Cleared as an `atomic_update`, and whether or not a slot was held: Ash
    # writes no attribute equal to the loaded value, and a struct read before a
    # resume already says `false`. Every transition here ends any hold.
    changeset
    |> Ash.Changeset.atomic_update(:holds_tenant_slot?, false)
    |> Ash.Changeset.before_action(&release_if_held/1)
  end

  # Read whichever way the struct points: a struct read before a resume says
  # `false` over a row that holds a slot, and trusting it would leak the slot.
  defp release_if_held(changeset) do
    if held?(changeset.data) do
      changeset
      # ⚠️ `after_write`, NOT `after_commit`, unlike the other modules sharing the
      # posture: a rollback must take the decrement back with it
      # (`Lagrange.Engine.Changes.Release`).
      |> Release.after_write(&Admission.release/1,
        describe:
          &("run #{&1.id} ended holding a tenant slot that could not be released " <>
              "-- the reconciler will converge it")
      )
    else
      changeset
    end
  end

  # The run row, locked until this transition commits. An unreadable row falls
  # back to the struct's answer, and the reconciler converges what that misses.
  defp held?(%Run{id: id} = run) do
    Run
    |> Ash.Query.filter(id == ^id)
    |> Ash.Query.select([:id, :holds_tenant_slot?])
    |> Ash.Query.lock("FOR UPDATE")
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, %Run{holds_tenant_slot?: held?}} -> held?
      _unreadable -> run.holds_tenant_slot? == true
    end
  end

  # ⚠️ Not atomic, like `Lagrange.Resource.Changes.RequireState`: this needs the
  # row as it was, and an atomic update has no `data` to read.
  @impl true
  def atomic(changeset, opts, _context) do
    # In `Run`'s terminal tail, see `Lagrange.Engine.Changes.TerminalTail`.
    Lagrange.Engine.Changes.TerminalTail.atomic(
      changeset,
      opts,
      "releasing a slot depends on whether the row held one -- see this module's docs"
    )
  end
end
