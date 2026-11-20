defmodule Lagrange.Integrations.Changes.BackToDraft do
  @moduledoc """
  New settings or credentials return an active connection to draft, to be
  checked again before use (`platform/FR-290/S2`). A draft or a paused
  connection keeps its state.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(%{data: %{state: :active}} = changeset, _opts, _context),
    do: AshStateMachine.transition_state(changeset, :draft)

  def change(changeset, _opts, _context), do: changeset
end
