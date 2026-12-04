defmodule Lagrange.Engine.Changes.TellPhaseOfExpiry do
  @moduledoc """
  Tells the product that a run's gate expired (`lifecycle
  on_decision_expired`, `agents/FR-392`).

  After the commit, behind `Lagrange.Engine.Changes.ExpireRunWithGate`, so the
  product's work carries the expired run's cause. Never fails the expiry:
  work that did not follow is logged, and the product's invariants catch it
  on the next sweep.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Changes.Release
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Gate
  alias Lagrange.Engine.Lifecycle
  alias Lagrange.Engine.Pipelines

  @impl true
  def change(changeset, _opts, _context) do
    Release.after_commit(changeset, &tell/1,
      describe: &"gate #{&1.id} expired but its run's product work did not follow"
    )
  end

  @impl true
  def atomic(_changeset, _opts, _context) do
    {:not_atomic, "tells the product after the gate's own commit -- see this module"}
  end

  defp tell(%Gate{} = gate) do
    Events.after_commit(fn ->
      Lifecycle.on_decision_expired(Pipelines.lifecycle(), gate)
    end)
  end
end
