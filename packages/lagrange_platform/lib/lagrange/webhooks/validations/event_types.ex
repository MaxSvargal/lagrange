defmodule Lagrange.Webhooks.Validations.EventTypes do
  @moduledoc "An endpoint subscribes to declared event types only (`webhooks/FR-002`)."
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  @impl true
  def validate(changeset, _opts, _context) do
    types = Ash.Changeset.get_attribute(changeset, :event_types) || []

    case types -- Lagrange.Webhooks.event_types() do
      [] ->
        :ok

      unknown ->
        {:error,
         field: :event_types, message: "unknown event types: " <> Enum.join(unknown, ", ")}
    end
  end
end
