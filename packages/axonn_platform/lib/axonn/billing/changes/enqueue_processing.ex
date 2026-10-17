defmodule Axonn.Billing.Changes.EnqueueProcessing do
  @moduledoc """
  Enqueues `Axonn.Billing.Workers.ProcessEvent` for the event just stored or
  retried, inside the write's transaction. A skipped upsert (a replay of a
  stored event) enqueues nothing.
  """
  use Ash.Resource.Change

  alias Axonn.Billing.Workers.ProcessEvent

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, event ->
      if Ash.Resource.get_metadata(event, :upsert_skipped) do
        {:ok, event}
      else
        case ProcessEvent.enqueue(event.id) do
          {:ok, _job} -> {:ok, event}
          {:error, error} -> {:error, error}
        end
      end
    end)
  end
end
