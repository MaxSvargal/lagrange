defmodule Lagrange.Tenancy.PurgeTest do
  @moduledoc "`Lagrange.Tenancy.Purge` reads a step in batches by its resource's primary key (`tenancy/FR-015`)."
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Platform.TestSupport.KeyedNote
  alias Lagrange.Platform.TestSupport.Notes
  alias Lagrange.Tenancy.Purge

  @tag subject: "Lagrange.Tenancy.Purge.purge/2/primary-key-not-id"
  test "removes a step's rows through a primary key not named id, and no other tenant's" do
    [a, b] = [Ecto.UUID.generate(), Ecto.UUID.generate()]
    for tenant <- [a, a, b], do: Notes.create_note!("note", tenant: tenant, authorize?: false)

    assert Purge.purge({KeyedNote, :tenant_id, []}, a) == [{"tenant_notes", 2}]

    assert KeyedNote
           |> Ash.read!(authorize?: false)
           |> Enum.map(& &1.tenant_id)
           |> Enum.filter(&(&1 in [a, b])) == [b]
  end
end
