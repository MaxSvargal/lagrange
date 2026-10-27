defmodule Lagrange.Engine.Changes.TerminalTail do
  @moduledoc """
  The atomic answer for a change in `Lagrange.Engine.Run`'s terminal tail,
  the resource-level `changes` block every ending shares.

  A resource-level change is consulted by EVERY update of the resource, so
  each tail change is asked whether it can run atomically even by an action
  it never applies to (`:note_events_archived`, the lease actions). Ash asks
  before it checks the change's `where`, and a `{:not_atomic, _}` there would
  make every one of those actions non-atomic, which `require_atomic? true`
  refuses.

  So a change placed in the tail with `tail_of: actions` answers `:ok` (it
  adds nothing) for an action outside `actions`, and its own reason for one
  inside. Placed anywhere else, without `tail_of`, it keeps its reason: the
  change needs the row as it was, and an atomic update has none.
  """
  @moduledoc tier: :internal

  @doc "The atomic answer: `:ok` outside the tail's actions, `{:not_atomic, reason}` inside."
  @spec atomic(Ash.Changeset.t(), keyword(), String.t()) :: :ok | {:not_atomic, String.t()}
  def atomic(changeset, opts, reason) do
    case Keyword.get(opts, :tail_of) do
      actions when is_list(actions) ->
        if changeset.action.name in actions, do: {:not_atomic, reason}, else: :ok

      nil ->
        {:not_atomic, reason}
    end
  end
end
