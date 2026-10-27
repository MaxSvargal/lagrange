defmodule Lagrange.Engine.Changes.RecordSupplied do
  @moduledoc """
  Records an admitted run's `supplied` artifact types after admission
  commits, never failing it (`engine/FR-401`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Artifacts

  @impl Ash.Resource.Change
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_transaction(changeset, fn
      _changeset, {:ok, run} = result ->
        Artifacts.record_supplied(run, nil)
        result

      _changeset, result ->
        result
    end)
  end
end
