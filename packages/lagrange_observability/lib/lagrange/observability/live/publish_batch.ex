defmodule Lagrange.Observability.Live.PublishBatch do
  @moduledoc """
  Publishes a kept batch on its source's topic after the commit
  (`observability/FR-021`); a repeat the identity refused is not published.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Observability.Live

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_transaction(changeset, fn
      _changeset, {:ok, batch} ->
        Live.broadcast(Live.source_topic(batch.source_id), {:batch, batch.source_id, batch.seq})
        {:ok, batch}

      _changeset, error ->
        error
    end)
  end
end
