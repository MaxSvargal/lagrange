defmodule Lagrange.Engine.Changes.CancelThreadRuns do
  @moduledoc """
  Cancels a deleted thread's runs in flight.

  `after_transaction`, not `after_action`. Cancelling a run emits its terminal
  event through `Lagrange.Engine.Changes.EmitTerminalEvent`, whose own
  `after_transaction` hook would announce a terminal before the thread delete
  committed, and a rollback would leave a phantom terminal for a live run. So the
  delete commits first and the runs are cancelled after.

  A node that dies between the commit and this hook leaves the runs executing.
  `Lagrange.Engine.Run`'s `:abandoned` read, swept by
  `Lagrange.Engine.Workers.RunReconcileWorker`, is the guarantee; this hook is the
  fast path that makes deletion feel immediate.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Cancellation

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_transaction(changeset, &cancel/2)
  end

  # ⚠️ Only on success. `after_transaction` fires for a rolled-back delete too,
  # and cancelling the runs of a thread that was **not** deleted would destroy
  # work on the strength of a write that did not happen.
  defp cancel(_changeset, {:ok, thread} = result) do
    {:ok, _count} = Cancellation.cancel_thread_runs(thread, authorize?: false)
    result
  end

  defp cancel(_changeset, result), do: result
end
