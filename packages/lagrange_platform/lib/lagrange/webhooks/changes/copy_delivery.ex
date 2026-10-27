defmodule Lagrange.Webhooks.Changes.CopyDelivery do
  @moduledoc "A replay takes its source's endpoint, event id, type and payload (`webhooks/FR-003`)."
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    id = Ash.Changeset.get_argument(changeset, :delivery_id)

    case Ash.get(Lagrange.Webhooks.Delivery, id, tenant: changeset.tenant, authorize?: false) do
      {:ok, source} ->
        Ash.Changeset.force_change_attributes(changeset, %{
          endpoint_id: source.endpoint_id,
          event_id: source.event_id,
          type: source.type,
          payload: source.payload
        })

      {:error, _not_found} ->
        Ash.Changeset.add_error(changeset, field: :delivery_id, message: "no such delivery")
    end
  end
end
