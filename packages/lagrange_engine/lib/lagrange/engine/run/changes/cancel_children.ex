defmodule Lagrange.Engine.Run.Changes.CancelChildren do
  @moduledoc """
  Cancels a flow run's live `parent: :cancel` children once its own
  ending has committed (`agents/FR-468`): a `detached:` child still running
  when its parent completes stops with it (`engine/FR-607`). A
  `parent: :detach` child runs on.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Cancellation
  alias Lagrange.Engine.Events

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> Ash.Changeset.set_context(%{warn_on_transaction_hooks?: false})
    |> Ash.Changeset.after_transaction(fn
      _changeset, {:ok, %{origin: :flow} = run} = result ->
        Events.after_commit(fn -> Cancellation.cancel_child_runs(run.id) end)
        result

      _changeset, result ->
        result
    end)
  end

  @impl true
  def atomic(changeset, opts, _context) do
    Lagrange.Engine.Changes.TerminalTail.atomic(
      changeset,
      opts,
      "the children are read for the run that ended"
    )
  end
end
