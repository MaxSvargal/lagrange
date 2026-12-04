defmodule Lagrange.Hosting.ReapClaimsTest do
  @moduledoc "A data store an extension claims is never an orphan."
  use Lagrange.Platform.DataCase,
    async: false,
    reason: "the inventory reads every data store on the shared cluster"

  alias Lagrange.Hosting.DataStore
  alias Lagrange.Hosting.ReapStorage
  alias Lagrange.Hosting.SandboxRecord

  @moduletag :committing
  @moduletag :machine_global
  @moduletag shares: [:pg_cluster]

  defp store do
    id = Ash.UUID.generate()
    assert {:ok, _} = DataStore.create(id)
    identifier = DataStore.identifier(id)
    on_exit(fn -> DataStore.drop_by_identifier(identifier) end)
    identifier
  end

  @tag subject: "Lagrange.Hosting.ReapStorage.inventory/1/extension-claims"
  test "a store an extension claims is not an orphan, and one it does not is" do
    {:ok, _witness} =
      Ash.create(
        SandboxRecord,
        %{
          id: Ash.UUID.generate(),
          owner_ref: "reap-claims",
          environment_ref: Ash.UUID.generate()
        },
        action: :provision,
        authorize?: false
      )

    claimed = store()
    unclaimed = store()

    assert {:ok, report} = ReapStorage.inventory(claims: [claimed])
    assert claimed in report.claimed
    refute claimed in report.orphan_databases
    assert unclaimed in report.orphan_databases

    for _pass <- 1..2,
        do:
          assert(
            {:ok, _} =
              ReapStorage.reap_storage(claims: [claimed], grace_seconds: 0, reclaim?: true)
          )

    assert {:ok, cluster} = DataStore.inventory()
    assert claimed in cluster.databases
    refute unclaimed in cluster.databases
  end

  @tag subject: "Lagrange.Extension.get/3/data-store-claims-default"
  test "an extension with no claims claims nothing" do
    assert Lagrange.Extension.get(Lagrange.Hosting.Extension, :data_store_claims) == []
  end
end
