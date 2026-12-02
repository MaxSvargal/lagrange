defmodule Lagrange.Hosting.ReapPassLogTest do
  @moduledoc "`deployment/FR-092/S1`: a reclaim pass logs what it found and reclaimed."
  # Sync: pg_cluster -- the pass reads every store on the cluster into its ledger.
  use Lagrange.Platform.DataCase,
    async: false,
    reason: "the pass reads every store on the cluster into its ledger"

  import Ecto.Query, only: [from: 2]
  import ExUnit.CaptureLog

  alias Lagrange.Hosting.DataStore
  alias Lagrange.Hosting.OrphanedStore
  alias Lagrange.Hosting.ReapStorage
  alias Lagrange.Hosting.SandboxRecord

  @moduletag :committing
  @moduletag :machine_global
  @moduletag shares: [:pg_cluster]

  @grace 3_600

  defp orphan_store do
    id = Ash.UUID.generate()
    assert {:ok, _} = DataStore.create(id)
    identifier = DataStore.identifier(id)
    on_exit(fn -> DataStore.drop_by_identifier(identifier) end)
    identifier
  end

  defp past_grace(identifier) do
    Lagrange.Platform.TestRepo.update_all(
      from(r in "hosting_orphaned_stores", where: r.identifier == ^identifier),
      set: [first_seen_at: DateTime.add(DateTime.utc_now(), -2 * @grace, :second)]
    )
  end

  defp ledger_outstanding do
    OrphanedStore |> Ash.Query.for_read(:outstanding) |> Ash.count!(authorize?: false)
  end

  @tag scenario: "deployment/FR-092/S1"
  test "a reclaim pass logs what it found and reclaimed" do
    {:ok, _witness} =
      Ash.create(
        SandboxRecord,
        %{id: Ash.UUID.generate(), owner_ref: "reap-log", environment_ref: Ash.UUID.generate()},
        action: :provision,
        authorize?: false
      )

    due = orphan_store()
    _within_grace = orphan_store()

    assert {:ok, _sighted} = ReapStorage.reap_storage(grace_seconds: @grace, reclaim?: true)

    past_grace(due)
    Logger.put_module_level(ReapStorage, :info)
    on_exit(fn -> Logger.delete_module_level(ReapStorage) end)

    log =
      capture_log([level: :info], fn ->
        assert {:ok, %{reclaimed: 1}} =
                 ReapStorage.reap_storage(grace_seconds: @grace, reclaim?: true)
      end)

    lines = for line <- String.split(log, "\n"), line =~ "storage reap pass", do: line
    assert [line] = lines
    assert ledger_outstanding() >= 1
    assert line =~ "storage reap pass: 1 reclaimed, #{ledger_outstanding()} outstanding"
  end
end
