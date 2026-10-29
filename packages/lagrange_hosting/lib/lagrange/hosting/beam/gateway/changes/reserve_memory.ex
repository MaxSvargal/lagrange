defmodule Lagrange.Hosting.Beam.Gateway.Changes.ReserveMemory do
  @moduledoc """
  Reserves a sandbox's memory cap against a gateway's capacity, refusing when
  the reservation would exceed the gateway's total.

  It defines no `atomic/3`: `change/3` reads then writes, so two concurrent
  placements that each read the same `memory_reserved_mb` can both find room
  and both write, overcommitting the gateway. Its unit of account is the
  builder's `:reserved_memory` meter, in megabytes.
  """
  use Ash.Resource.Change

  alias Ash.Error.Changes.InvalidAttribute

  @impl true
  def change(changeset, _opts, _context) do
    requested = Ash.Changeset.get_argument(changeset, :memory_mb)
    reserved = Ash.Changeset.get_data(changeset, :memory_reserved_mb) || 0
    total = Ash.Changeset.get_data(changeset, :memory_total_mb) || 0

    if reserved + requested > total do
      Ash.Changeset.add_error(
        changeset,
        InvalidAttribute.exception(
          field: :memory_reserved_mb,
          message:
            "reserving #{requested}MB would exceed capacity " <>
              "(#{reserved}MB reserved of #{total}MB)"
        )
      )
    else
      Ash.Changeset.change_attribute(changeset, :memory_reserved_mb, reserved + requested)
    end
  end
end
