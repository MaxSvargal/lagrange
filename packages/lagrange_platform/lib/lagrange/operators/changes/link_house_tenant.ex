defmodule Lagrange.Operators.Changes.LinkHouseTenant do
  @moduledoc """
  Links a new operator to the house tenant, provisioning it on first use.
  `:provision_house` is an upsert on the partial
  unique index, so concurrent creates link the same tenant.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      case Lagrange.Tenancy.provision_house_tenant(authorize?: false) do
        {:ok, house} ->
          Ash.Changeset.force_change_attribute(changeset, :house_tenant_id, house.id)

        {:error, error} ->
          Ash.Changeset.add_error(changeset, error)
      end
    end)
  end
end
