defmodule Lagrange.Engine.Run.Changes.EmitEnd do
  @moduledoc """
  Emits the run's end signal from `Lagrange.Engine.Signals`
  (`engine/FR-559`) in the action that ends it, so a listener delivered
  inline runs in that transaction and a durable one is enqueued in it. The
  run's tenant is passed explicitly: `Run` has no Ash multitenancy to
  carry it. An emit that fails fails the move, as a listener's failure
  would.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Signals

  @impl true
  def change(changeset, opts, _context) do
    Ash.Changeset.after_action(changeset, fn changeset, run ->
      payload = payload(changeset, run)

      with :ok <-
             Ash.Signals.emit(changeset, Signals, opts[:signal], payload, tenant: run.tenant_id),
           do: {:ok, run}
    end)
  end

  defp payload(changeset, run) do
    %{
      run_id: run.id,
      pipeline: to_string(run.pipeline),
      # `complete` clears the current step, so the step it ended on is the one before.
      step: name(run.failed_stage || run.current_stage || changeset.data.current_stage),
      subject_resource: run.subject_resource,
      subject_id: run.subject_id,
      outcome: to_string(run.terminal_cause),
      tenant_id: run.tenant_id
    }
  end

  defp name(nil), do: nil
  defp name(step), do: to_string(step)
end
