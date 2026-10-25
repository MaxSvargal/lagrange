defmodule Axonn.Tenancy.Changes.HouseName do
  @moduledoc """
  Names the house tenant "Axonn", or "Axonn house" if a customer organization
  holds "Axonn" (the bootstrap script's default first name).

  A taken name would trip the name index, which the upsert's `ON CONFLICT`
  does not arbitrate. An existing house keeps its name, so the upsert returns
  it. Runs in `before_action` after `LockHouse`, so two callers pick the same
  name.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Query

  alias Axonn.Tenancy.Tenant

  @candidates ["Axonn", "Axonn house"]

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> Ash.Changeset.force_change_attribute(:name, hd(@candidates))
    |> Ash.Changeset.before_action(fn changeset ->
      Ash.Changeset.force_change_attribute(changeset, :name, name())
    end)
  end

  defp name do
    case Tenant
         |> Ash.Query.filter(house? == true)
         |> Ash.Query.select([:name])
         |> Ash.read_one!(authorize?: false) do
      %Tenant{name: name} ->
        name

      nil ->
        taken =
          Tenant
          |> Ash.Query.filter(name in ^@candidates)
          |> Ash.Query.select([:name])
          |> Ash.read!(authorize?: false)
          |> MapSet.new(& &1.name)

        Enum.find(@candidates, &(not MapSet.member?(taken, &1))) ||
          "Axonn house #{System.unique_integer([:positive])}"
    end
  end
end
