defmodule Lagrange.Engine.RunEvent.Validations.RunIsLive do
  @moduledoc """
  Refuses an event whose run has already reached a terminal state, so nothing
  outlives the run it belongs to.

  Killing the invocation (`Lagrange.Engine.Changes.ReapInvocation`) covers the
  common case but cannot be the guarantee: the reap and the write race, and a
  writer that is not an invocation is not reached by it. Every emitter reaches
  the row through `:emit`, so the record refuses on its own behalf.

  ⚠️ The `:terminal` event is exempt:
  `Lagrange.Engine.Changes.EmitTerminalEvent` writes it inside the transition's own
  transaction, where the run already reads terminal.

  ⚠️ So is `:run_restored` (`agents/FR-335`): the platform writes it after a
  failed run's end, once the restore has run.

  ⚠️ So is a compensation's result that `Lagrange.Engine.Flow.LeftWork` writes
  for a member who undid what a run whose person left kept done
  (`engine/FR-571`): a `:step_compensated` or `:compensation_failed` event
  whose changeset context carries `compensation_after_end: true`. The runner's
  own compensations run before the failure, and stay refused after it.

  Nothing else is exempt. It asks `Lagrange.Scope.Checks.parent/3` for the run,
  so it shares the one read the ownership check and the tenant fill use
  (`tenancy/FR-017`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Engine.Run

  @impl true
  def init(opts), do: {:ok, opts}

  @impl true
  def validate(changeset, _opts, _context) do
    case Ash.Changeset.get_attribute(changeset, :kind) do
      # See the moduledoc: this is the event that records the terminal state,
      # written inside the transaction that sets it.
      :terminal -> :ok
      :run_restored -> :ok
      kind when kind in [:step_compensated, :compensation_failed] -> undone(changeset)
      _other_kind -> live?(changeset, Ash.Changeset.get_attribute(changeset, :run_id))
    end
  end

  defp undone(%{context: %{compensation_after_end: true}}), do: :ok

  defp undone(changeset),
    do: live?(changeset, Ash.Changeset.get_attribute(changeset, :run_id))

  # A run that cannot be read is not this validation's error to report. The
  # attribute's own `allow_nil? false` and the foreign key already refuse a
  # missing one, and answering here would replace their message with a worse one.
  defp live?(_changeset, nil), do: :ok

  defp live?(changeset, run_id) do
    case Lagrange.Scope.Checks.parent(changeset, Run, run_id) do
      %Run{state: state} -> not_terminal(state)
      nil -> :ok
    end
  end

  defp not_terminal(state) do
    if state in Run.terminal_states() do
      {:error,
       field: :run_id,
       message:
         "a run in #{inspect(state)} accepts no further events: an event after the " <>
           "terminal one is an invocation that outlived its run, not a straggler",
       vars: [state: state]}
    else
      :ok
    end
  end
end
