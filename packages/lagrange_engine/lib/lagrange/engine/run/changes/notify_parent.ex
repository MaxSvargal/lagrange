defmodule Lagrange.Engine.Run.Changes.NotifyParent do
  @moduledoc """
  Signals a child flow run's parent with `:child_finished` once the child's
  ending has committed (`agents/FR-468`). A parent already over takes no
  signal; a refused signal is logged (`engine/FR-594`) and never fails the
  ending.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Flow.Signals

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> Ash.Changeset.set_context(%{warn_on_transaction_hooks?: false})
    |> Ash.Changeset.after_transaction(fn
      _changeset, {:ok, %{parent_run_id: parent} = run} = result when is_binary(parent) ->
        Events.after_commit(fn ->
          Signals.sent("child_finished from run #{run.id}", parent, Signals.child_finished(run))
        end)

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
      "the parent is signalled about the ending the child reached"
    )
  end
end
