defmodule Lagrange.Integrations.Changes.Provider do
  @moduledoc """
  A new connection names a provider the product declares and offers here
  (`platform/FR-289/S1`); its direction is the declaration's.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Product.Declaration

  @impl true
  def change(changeset, _opts, _context) do
    name = Ash.Changeset.get_attribute(changeset, :provider)

    case Lagrange.Integrations.adapter(name) do
      {:ok, _adapter} ->
        Ash.Changeset.force_change_attribute(
          changeset,
          :direction,
          Declaration.provider(name).direction
        )

      {:error, failure} ->
        Ash.Changeset.add_error(changeset, field: :provider, message: failure.reason)
    end
  end
end
