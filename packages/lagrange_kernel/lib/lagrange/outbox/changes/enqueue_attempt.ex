defmodule Lagrange.Outbox.Changes.EnqueueAttempt do
  @moduledoc """
  Inserts a fresh attempt job for a retried run, in the retry's transaction,
  with the effect's full attempt budget (`platform/FR-021`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Outbox
  alias Lagrange.Outbox.Attempt
  alias Lagrange.Outbox.Run

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, run ->
      full = Ash.get!(Run, run.id, authorize?: false)

      case Outbox.enqueue(full, Attempt.retry(full)) do
        {:ok, _job} -> {:ok, run}
        {:error, error} -> {:error, error}
      end
    end)
  end
end
