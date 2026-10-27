defmodule Lagrange.Webhooks.Changes.DiscardPending do
  @moduledoc "A disabled endpoint's pending deliveries are discarded, kept for replay (`webhooks/FR-003`)."
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Query

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, endpoint ->
      Lagrange.Webhooks.Delivery
      |> Ash.Query.filter(endpoint_id == ^endpoint.id and status == :pending)
      |> Ash.bulk_update(:discard, %{},
        tenant: endpoint.tenant_id,
        authorize?: false,
        strategy: [:atomic, :stream],
        return_errors?: true
      )
      |> case do
        %Ash.BulkResult{status: :success} -> {:ok, endpoint}
        %Ash.BulkResult{errors: errors} -> {:error, errors}
      end
    end)
  end
end
