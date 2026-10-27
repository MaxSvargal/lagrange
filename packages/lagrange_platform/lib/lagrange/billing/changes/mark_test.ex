defmodule Lagrange.Billing.Changes.MarkTest do
  @moduledoc """
  Marks a payment taken by a provider in test mode, so the history keeps
  saying so after the provider goes live (`billing/FR-031`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    case Ash.Changeset.fetch_change(changeset, :provider) do
      {:ok, id} when is_binary(id) ->
        provider = Lagrange.Billing.Payments.offered_provider(id)

        Ash.Changeset.force_change_attribute(
          changeset,
          :test,
          !!provider && provider.mode() == :test
        )

      _unchanged ->
        changeset
    end
  end
end
