defmodule Lagrange.Engine.Changes.ExpireRunWithGate do
  @moduledoc """
  Expires the run a gate belongs to, once the gate itself has expired. A
  gate its stage asked carries on instead (`Lagrange.Engine.Gates.carry_on/2`).

  An expired gate's run is expired too, on `Gate`'s `:expire` action
  itself: an `AshOban` trigger runs one action, not a domain function, and a bare
  gate expiry would leave its run `:awaiting_input` forever.

  ## `after_transaction`, not `after_action`

  The gate's transition is the fact that cannot be taken back. Expiring the run is
  its consequence and must not roll the gate back to an `:open` state no sweep will
  find again; a run one step behind its gate for one pass is the lesser failure.

  ## Never fails the primary transition

  A run no longer `:awaiting_input` when its gate expires is tolerated: a decision,
  a cancellation or an earlier expiry may have moved it on. The gate's own
  `Lagrange.Resource.Changes.RequireState` guard decides whether the gate expiry
  is legitimate.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Changes.Release
  alias Lagrange.Engine.Gates

  @impl true
  def change(changeset, _opts, _context) do
    # ⚠️ `after_commit` and the never-fail posture come from
    # `Lagrange.Engine.Changes.Release`; a run that would not follow its gate is logged.
    Release.after_commit(changeset, &expire_run/1,
      describe: &"gate #{&1.id} expired but its run #{&1.run_id} did not"
    )
  end

  @impl true
  def atomic(_changeset, _opts, _context) do
    {:not_atomic,
     "expiring the run this gate belongs to reads the gate's own committed write first"}
  end

  defp expire_run(gate) do
    with {:ok, run} <- Ash.get(Run, gate.run_id, authorize?: false) do
      expire_if_awaiting(run, gate)
    end
  end

  # A question its stage asked (`agents/FR-331`) carries on with the
  # assumed answers rather than expiring the run.
  defp expire_if_awaiting(%Run{state: :awaiting_input} = run, gate) do
    with :expire <- Gates.carry_on(gate, authorize?: false),
         {:ok, _run} <- Engine.expire_run(run, %{}, authorize?: false) do
      :ok
    else
      {:ok, _run} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  # Already moved on for some other reason (decided, cancelled, expired by an
  # earlier pass) -- not this change's business to undo or repeat.
  defp expire_if_awaiting(%Run{}, _gate), do: :ok
end
