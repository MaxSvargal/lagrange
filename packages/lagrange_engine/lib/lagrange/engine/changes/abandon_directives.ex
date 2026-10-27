defmodule Lagrange.Engine.Changes.AbandonDirectives do
  @moduledoc """
  Accounts for the sentences a run ended without ever delivering.

  Attached to the terminal transitions, so accounting for pending directives is
  a property of terminating rather than of each path that ends a run.

  Inside the transaction (`Release.after_write`), unlike
  `Lagrange.Engine.Changes.ReapInvocation`: stamping `undelivered_at` is a database
  write a rolled-back ending must take with it. A run whose ending failed and
  will be retried is still `:running`, and its sentences are still deliverable.

  It never fails the transition: an `{:error, _}` is logged and the ending
  stands. A pending directive on a terminal run is refused delivery anyway.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Changes.Release
  alias Lagrange.Engine.Teardown

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> Release.after_write(&Teardown.abandon_directives(&1.id),
      describe: &"run #{&1.id} ended but its pending directives were not accounted for"
    )
    # The same ending frees the conversation for a brief held behind the run.
    |> Release.after_write(&Teardown.queue_held_brief/1,
      describe: &"run #{&1.id} ended but the brief held behind it was not queued"
    )
  end

  @impl true
  def atomic(changeset, opts, _context) do
    # In `Run`'s terminal tail, see `Lagrange.Engine.Changes.TerminalTail`.
    Lagrange.Engine.Changes.TerminalTail.atomic(
      changeset,
      opts,
      "abandoning reads the run's pending directives and stamps each one -- see this module"
    )
  end
end
