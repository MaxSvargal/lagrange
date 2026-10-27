defmodule Lagrange.Engine.Changes.ReapInvocation do
  @moduledoc """
  Stops the model invocation a run still had in flight, as part of the
  transition that ends the run.

  Attached to the terminal transitions, so stopping the invocation is a property
  of terminating rather than of each path that ends a run.

  ⚠️ An invocation nobody stops outlives the terminal event: it goes on to make
  billed model calls and write consumption rows against a run that is over.

  `after_transaction`, on success only: a rollback does not revive a killed
  process. The window between commit and kill is why reaping is not the
  guarantee; `Lagrange.Engine.RunEvent`'s emit validation and
  `Lagrange.ModelAccess.Consumption.record_delegated/3` refuse what arrives regardless.

  It never fails the transition (`Lagrange.Engine.Changes.Release`'s posture).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Changes.Release
  alias Lagrange.Engine.Teardown

  @impl true
  def change(changeset, _opts, _context) do
    # ⚠️ `after_commit` and the never-fail posture come from
    # `Lagrange.Engine.Changes.Release`. `reap_invocation/1` answers `:ok` either way,
    # so `describe` is never reached; it is there because the posture is the contract.
    Release.after_commit(changeset, &Teardown.reap_invocation(&1.id),
      describe: &"run #{&1.id} ended but its invocation could not be reaped"
    )
  end

  @impl true
  def atomic(changeset, opts, _context) do
    # In `Run`'s terminal tail, see `Lagrange.Engine.Changes.TerminalTail`.
    Lagrange.Engine.Changes.TerminalTail.atomic(
      changeset,
      opts,
      "reaping reads the run id and runs after the transaction -- see this module"
    )
  end
end
