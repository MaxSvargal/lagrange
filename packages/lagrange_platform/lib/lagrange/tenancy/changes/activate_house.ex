defmodule Lagrange.Tenancy.Changes.ActivateHouse do
  @moduledoc """
  Activates the house tenant the upsert just inserted.

  Acts only on a row still `:provisioning`. If a concurrent caller activated
  it first, the stored row is returned.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, tenant ->
      if tenant.state == :provisioning do
        case tenant
             |> Ash.Changeset.for_update(:activate, %{}, authorize?: false)
             |> Ash.update() do
          {:ok, active} -> {:ok, active}
          {:error, _} -> Ash.get(Lagrange.Tenancy.Tenant, tenant.id, authorize?: false)
        end
      else
        {:ok, tenant}
      end
    end)
  end
end
