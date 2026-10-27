defmodule Lagrange.Engine.Changes.ReleaseRunSlot do
  @moduledoc """
  Gives a tenant's concurrent-run slot back.

  **A release cannot be refused**, unlike `Lagrange.Engine.Changes.ReserveRunSlot`.
  It runs inside the transition that ends a run, and a guard here would make the
  run's terminal state contingent on a counter agreeing with it.

  So the decrement floors at zero rather than refusing below it:

      SET active_runs = (CASE WHEN active_runs > 0 THEN active_runs - 1 ELSE 0 END)

  A floor reached is drift, which `Lagrange.Engine.Workers.RunReconcileWorker`
  converges by recomputing the counter from the runs that hold slots.

  ⚠️ The fairness cursor is not moved: moving it on release would hand the
  next admission back to the thread that just finished.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Expr

  @impl true
  def init(opts), do: {:ok, opts}

  # Documents the arithmetic; unreachable while `:release_slot` declares
  # `require_atomic? true`. See `ReserveRunSlot` on why both exist.
  @impl true
  def change(changeset, _opts, _context) do
    current = Ash.Changeset.get_data(changeset, :active_runs) || 0
    Ash.Changeset.change_attribute(changeset, :active_runs, max(current - 1, 0))
  end

  @impl true
  def atomic(_changeset, _opts, _context) do
    {:atomic,
     %{
       active_runs: Ash.Expr.expr(if(active_runs > 0, do: active_runs - 1, else: 0))
     }}
  end
end
