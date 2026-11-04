defmodule Lagrange.Engine.BoundExpiredGateMigrationTest do
  @moduledoc "`platform/FR-104`: the expired-gate index rolls back and forward on a real database."
  # Sync: shared_sandbox -- drops and recreates an index of engine_gates inside the test's transaction.
  use Lagrange.Engine.Test.DataCase, async: false

  @moduletag scenario: "platform/FR-104/S1"
  @moduletag subject: "platform/FR-104/S1"

  @tenant_keyed 20_261_101_215_956
  @unkeyed 20_261_101_215_957
  @migrations Path.expand("../../../priv/repo/migrations", __DIR__)

  defp migrate(direction) do
    Ecto.Migrator.run(Repo, @migrations, direction,
      to: @tenant_keyed,
      log: false,
      migration_lock: false
    )
  end

  defp expiry_index do
    %{rows: rows} =
      Repo.query!("SELECT indexdef FROM pg_indexes WHERE indexname = 'engine_gates_open_expiry'")

    List.flatten(rows)
  end

  test "the down rebuilds the tenant-keyed index and the up drops it" do
    assert [_keyed_on_expiry] = expiry_index()

    # Later migrations roll back with it; the two under test come last.
    assert [@tenant_keyed, @unkeyed | _later] = :down |> migrate() |> Enum.sort()
    assert [definition] = expiry_index()
    assert definition =~ "(tenant_id, expires_at)"
    assert definition =~ "WHERE (state = 'open'"

    assert [@tenant_keyed] = migrate(:up)
    assert [] = expiry_index()
  end
end
