defmodule Lagrange.Webhooks.Validations.Destination do
  @moduledoc "An endpoint's URL resolves to a public address (`webhooks/FR-002`)."
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Http.Destination

  @impl true
  def validate(changeset, _opts, _context) do
    case Ash.Changeset.get_attribute(changeset, :url) do
      url when is_binary(url) ->
        case Destination.resolve(url) do
          {:ok, _destination} -> :ok
          {:error, refusal} -> {:error, field: :url, message: Destination.describe(refusal)}
        end

      _missing ->
        :ok
    end
  end
end
