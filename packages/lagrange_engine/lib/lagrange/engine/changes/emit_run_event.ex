defmodule Lagrange.Engine.Changes.EmitRunEvent do
  @moduledoc """
  Allocates a run event's `seq` and fans it out live -- both halves of one
  action.

  No operation on this resource dispatches without appending or appends without
  dispatching, so a run is never *streamed but not recorded*.

  The dispatch is an `after_transaction` hook on success: inside the transaction it
  could announce a row a rollback removes. After commit, the only failure left is
  recorded-but-not-streamed, and it heals when a subscriber re-reads history.

  ## How `seq` is allocated

  `Lagrange.Engine.RunCursor :advance` in a `before_action` hook: one
  `INSERT ... ON CONFLICT (run_id) DO UPDATE SET last_event_seq = last_event_seq + 1
  RETURNING`, so the cursor row's write lock is held until this action's
  transaction commits. A second emitter blocks on it: gapless, monotonic, no
  retry. The run's own row is never locked or written (`agents/FR-434/S1`).

  Not a PostgreSQL sequence (`nextval` leaves gaps on rollback, which a joiner
  cannot tell from an event still coming), not `MAX(seq) + 1` (concurrent
  emitters collide), and not an advisory lock on a hashed id (two
  representations of one id take different locks).

  ⚠️ The `(run_id, seq)` identity on `Lagrange.Engine.RunEvent` is the independent check:
  if this module is wrong, the second insert fails loudly.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.{Events, Run, RunCursor}
  alias Lagrange.Resource.Changes.ReadParent
  alias Lagrange.Scope.Checks

  @impl true
  def change(changeset, _opts, _context) do
    changeset =
      changeset
      |> Ash.Changeset.before_action(&allocate_seq/1)
      |> Ash.Changeset.after_action(&publish_outward/2)

    # See `:fan_out?` on `Lagrange.Engine.RunEvent`: the hook is not attached when
    # fan-out is declined.
    #
    # ⚠️ Ash warns about an `after_transaction` hook inside a surrounding transaction;
    # it is safe here because `Events.publish/1` queues inside that boundary and
    # drains after the commit. Silenced here, not in `config/config.exs`.
    if Ash.Changeset.get_argument(changeset, :fan_out?) do
      changeset
      |> Ash.Changeset.set_context(%{warn_on_transaction_hooks?: false})
      |> Ash.Changeset.after_transaction(&dispatch/2)
    else
      changeset
    end
  end

  defp allocate_seq(changeset) do
    run_id = Ash.Changeset.get_attribute(changeset, :run_id)

    # The emit has already passed `Checks.OwnsParent` on this run, and the
    # cursor is the run's.
    case Ash.create(advance(changeset, run_id), authorize?: false) do
      {:ok, cursor} ->
        Ash.Changeset.force_change_attribute(changeset, :seq, cursor.last_event_seq)

      {:error, _} ->
        # Reachable only past the platform-admin bypass: for every other actor
        # `Checks.OwnsParent` has already refused a run it could not read.
        Ash.Changeset.add_error(changeset,
          field: :run_id,
          message: "run does not exist"
        )
    end
  end

  # ⚠️ The key is set after the build: given as input, the cursor's create
  # reads the run again instead of keeping this emit's (`tenancy/FR-017`).
  defp advance(changeset, run_id) do
    cursor =
      RunCursor
      |> Ash.Changeset.for_create(:advance, %{}, authorize?: false, require?: false)
      |> Ash.Changeset.force_change_attribute(:run_id, run_id)

    case Checks.parent(changeset, Run, run_id) do
      nil -> cursor
      run -> ReadParent.keep(cursor, Run, run_id, run)
    end
  end

  defp publish_outward(_changeset, event) do
    case Lagrange.Engine.EventCatalogue.publish(event) do
      :ok -> {:ok, event}
      {:error, reason} -> {:error, reason}
    end
  end

  defp dispatch(_changeset, {:ok, event} = result) do
    case Events.publish(event) do
      {:ok, _} ->
        result

      {:error, reason} ->
        # Recorded but not streamed. Logged rather than raised: the row is
        # committed and a reconnecting subscriber will read it from PostgreSQL,
        # so failing the action here would report a loss that did not happen.
        require Logger

        Logger.warning(
          "agents: run event #{event.id} (run #{event.run_id} seq #{event.seq}) " <>
            "was persisted but not fanned out: #{inspect(reason)}"
        )

        result
    end
  end

  defp dispatch(_changeset, result), do: result
end
