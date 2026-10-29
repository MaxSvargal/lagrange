defmodule Lagrange.Tenancy.Changes.QueueExport do
  @moduledoc """
  Captures an export's recipients and queues its job in the creating
  transaction (`tenancy/FR-031`): the members' addresses, else the
  operators' address.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Tenancy.Lifecycle
  alias Lagrange.Tenancy.Workers.ExportTenant

  @impl true
  def change(changeset, _opts, context) do
    tenant_id = Ash.Changeset.get_attribute(changeset, :tenant_id)

    changeset
    |> Ash.Changeset.force_change_attribute(:recipients, recipients(tenant_id))
    |> requested_by(context.actor)
    |> Ash.Changeset.after_action(fn _changeset, run ->
      case Oban.insert(ExportTenant.job(run.id)) do
        {:ok, _job} -> {:ok, run}
        {:error, reason} -> {:error, reason}
      end
    end)
  end

  defp requested_by(changeset, %{id: id}) when is_binary(id),
    do: Ash.Changeset.force_change_attribute(changeset, :requested_by_id, id)

  defp requested_by(changeset, _actor), do: changeset

  defp recipients(nil), do: []

  defp recipients(tenant_id) do
    case Lifecycle.collect(:export_recipients, [tenant_id]) |> List.flatten() |> Enum.uniq() do
      [] -> List.wrap(Lagrange.Tenancy.Export.config()[:operators_address])
      addresses -> addresses
    end
  end
end
