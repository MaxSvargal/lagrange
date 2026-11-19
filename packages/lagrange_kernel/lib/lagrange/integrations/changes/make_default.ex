defmodule Lagrange.Integrations.Changes.MakeDefault do
  @moduledoc """
  Makes the connection its direction's default: the organization's previous
  default of that direction, in any state, stops being the default first, in
  the same transaction, so the partial identity never sees two
  (`platform/FR-291/S1`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Query

  alias Lagrange.Integrations.Connection

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> Ash.Changeset.before_action(&clear_others/1)
    |> Ash.Changeset.force_change_attribute(:default?, true)
  end

  defp clear_others(changeset) do
    %{id: id, tenant_id: tenant_id, direction: direction} = changeset.data

    Connection
    |> Ash.Query.filter(direction == ^direction and default? == true and id != ^id)
    |> Ash.bulk_update(:clear_default, %{},
      tenant: tenant_id,
      authorize?: false,
      strategy: [:atomic, :stream],
      return_errors?: true
    )
    |> case do
      %Ash.BulkResult{status: :success} -> changeset
      %Ash.BulkResult{errors: errors} -> Ash.Changeset.add_error(changeset, errors)
    end
  end
end
