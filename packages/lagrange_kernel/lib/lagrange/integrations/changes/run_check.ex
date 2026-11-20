defmodule Lagrange.Integrations.Changes.RunCheck do
  @moduledoc """
  A connection becomes active only when its provider's `check/1` passes
  (`platform/FR-290`). The check runs before the transaction, so no row is
  held while the provider answers; a failing check fails the action with the
  provider's reason and the connection keeps its state.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Integrations.Inputs

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_transaction(changeset, fn changeset ->
      case check(changeset.data) do
        :ok ->
          Ash.Changeset.force_change_attribute(changeset, :checked_at, DateTime.utc_now())

        {:error, failure} ->
          Ash.Changeset.add_error(changeset, field: :state, message: failure.reason)
      end
    end)
  end

  defp check(connection) do
    with {:ok, adapter} <- Lagrange.Integrations.adapter(connection.provider),
         {:ok, context} <- Inputs.context(connection, adapter, nil) do
      adapter.check(context)
    end
  end
end
