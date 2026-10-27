defmodule Lagrange.Engine.Changes.ReserveRunSlot do
  @moduledoc """
  Takes one of a tenant's concurrent-run slots, or refuses.

  The check, the increment and the fairness cursor are **one statement**:

      UPDATE engine_tenant_admissions AS a0
         SET active_runs = a0.active_runs + 1,
             last_admitted_thread_id = $thread
       WHERE a0.id = $id
         AND a0.active_runs < a0.concurrent_run_cap

  A row updated is a slot held; no row updated is PostgreSQL's refusal.

  The guard is a `filter` in `change/3`, and `atomic/3` declines: a filter
  added inside `atomic/3` is silently discarded (`Ash.Actions.Update.run/4` takes
  the filter from the original changeset), so the reservation would succeed even
  at `concurrent_run_cap: 0`. Hence `require_atomic? false`. The increment is
  still an `atomic_update/3`, evaluated against the row.

  No `coalesce` on `active_runs`: `NULL < cap` matches no row, so a null fails closed.

  The cursor moves in the same statement: a second write would let two admissions
  read the old cursor and pick the same thread.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Ash.Error.Changes.InvalidArgument

  require Ash.Expr

  @impl true
  def init(opts), do: {:ok, opts}

  @impl true
  def change(changeset, _opts, _context) do
    case thread_id(changeset) do
      {:ok, thread_id} ->
        changeset
        # The cap check. In the `UPDATE`'s own qualification, which is the
        # clause `READ COMMITTED` re-evaluates against the new row version when
        # a lock releases -- see the moduledoc and
        # `Lagrange.Resource.Changes.RequireState`.
        |> Ash.Changeset.filter(Ash.Expr.expr(active_runs < concurrent_run_cap))
        # The increment. An expression, not a value read off the struct: this
        # is the half `ReserveMemory` gets wrong, and it is unaffected by the
        # action being non-atomic.
        |> Ash.Changeset.atomic_update(:active_runs, Ash.Expr.expr(active_runs + 1))
        |> Ash.Changeset.change_attribute(:last_admitted_thread_id, thread_id)

      {:error, message} ->
        Ash.Changeset.add_error(
          changeset,
          InvalidArgument.exception(field: :thread_id, message: message)
        )
    end
  end

  # ⚠️ Implemented, and it refuses: a silent `{:atomic, _}` that dropped the cap
  # check would look exactly like the fix.
  @impl true
  def atomic(_changeset, _opts, _context) do
    {:not_atomic,
     "the cap check must be part of the UPDATE's own filter, and a filter added " <>
       "from atomic/3 is discarded by Ash.Actions.Update -- see this module's docs"}
  end

  # Required rather than defaulted to `nil`: a reservation that named no thread
  # would leave the cursor stale, and fairness would degrade to first-come-first-
  # served with every count-only test still passing.
  defp thread_id(changeset) do
    case Ash.Changeset.get_argument(changeset, :thread_id) do
      nil -> {:error, "a reservation names the thread it is admitting for"}
      thread_id when is_binary(thread_id) -> {:ok, thread_id}
      other -> {:error, "#{inspect(other)} is not a thread id"}
    end
  end
end
