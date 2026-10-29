defmodule Lagrange.Hosting.DataStoreAuditTest do
  @moduledoc """
  Every sandbox database creation and destruction is recorded, attributable to
  the tenant, project, and environment it was performed for (003 T042,
  a data-store audit).

  ## Why this is separate from the provision saga's record

  `Provision` already writes one `OperationRecord` for the sandbox as a whole.
  That is a different claim: it says a provision happened, not that a
  *database* was created. The rule here is an audit requirement over the
  data store specifically, and the two diverge exactly where it matters —
  a destroy sweep that removes an orphaned database with no registry row
  behind it produces no sandbox-level record at all, and that is precisely
  the event an auditor most needs to see.

  ## Attribution is stored, not traversed

  The environment and project rows a record points at may be gone by the time
  anyone reads the audit trail — a destroyed sandbox usually means a destroyed
  environment. The record therefore carries who it was for, rather than a
  reference to be followed.
  """
  use Lagrange.Platform.DataCase, async: true
  # guards: unstated -- every sandbox database create and destroy is recorded with attribution

  # These tests really create and drop databases, which cannot happen inside
  # the sandbox transaction.
  # Creates `CREATE DATABASE` / `CREATE ROLE` objects, which live in the
  # Postgres CLUSTER and not in this run's own database. `MIX_TEST_PARTITION`
  # separates databases and nothing above them, so this runs unpartitioned --
  # see `test_helper.exs` for what a partitioned run gives up by skipping it.
  @moduletag :machine_global
  @moduletag shares: [:pg_cluster]

  alias Lagrange.Hosting.DataStore

  require Ash.Query

  defp attribution do
    %{
      owner_ref: "owner-#{System.unique_integer([:positive])}",
      project_ref: "project-#{System.unique_integer([:positive])}",
      environment_ref: "env-#{System.unique_integer([:positive])}"
    }
  end

  defp records_for(sandbox_id) do
    Lagrange.Hosting.OperationRecord
    |> Ash.Query.filter(sandbox_ref == ^sandbox_id)
    |> Ash.read!(authorize?: false)
  end

  describe "creation" do
    @tag subject: "Lagrange.Hosting.DataStore/records-creation-full-attribution"
    test "records the creation with full attribution" do
      sandbox_id = Ash.UUID.generate()
      who = attribution()

      assert {:ok, _store} = DataStore.create(sandbox_id, who)
      on_exit(fn -> DataStore.destroy(sandbox_id) end)

      assert [record] =
               Enum.filter(records_for(sandbox_id), &(&1.action == :create_data_store))

      assert record.result == :success
      assert record.owner_ref == who.owner_ref
      assert record.project_ref == who.project_ref
      assert record.environment_ref == who.environment_ref
    end

    @tag subject: "Lagrange.Hosting.DataStore/records-failed-creation"
    test "records a failed creation" do
      # A create that fails is the case an audit trail most needs, because it
      # is the one where an operator later asks what was attempted.
      sandbox_id = Ash.UUID.generate()
      who = attribution()

      assert {:ok, _} = DataStore.create(sandbox_id, who)
      on_exit(fn -> DataStore.destroy(sandbox_id) end)

      # Second create against the same identifier: the database already exists.
      _ = DataStore.create(sandbox_id, who)

      records = Enum.filter(records_for(sandbox_id), &(&1.action == :create_data_store))
      assert length(records) == 2
    end
  end

  describe "destruction" do
    @tag subject: "Lagrange.Hosting.DataStore/records-destruction-full-attribution"
    test "records the destruction with full attribution" do
      sandbox_id = Ash.UUID.generate()
      who = attribution()

      {:ok, _} = DataStore.create(sandbox_id, who)
      assert :ok = DataStore.destroy(sandbox_id, who)

      assert [record] =
               Enum.filter(records_for(sandbox_id), &(&1.action == :destroy_data_store))

      assert record.result == :success
      assert record.owner_ref == who.owner_ref
      assert record.project_ref == who.project_ref
      assert record.environment_ref == who.environment_ref
    end

    @tag subject: "Lagrange.Hosting.DataStore/records-destroy-database-was-already-gone"
    test "records a destroy of a database that was already gone" do
      # `FR-013` makes this return `:ok`, and it would be easy to record
      # nothing because nothing happened. The sweep still ran, and an audit
      # trail that omits it cannot answer "was this ever cleaned up".
      sandbox_id = Ash.UUID.generate()
      who = attribution()

      assert :ok = DataStore.destroy(sandbox_id, who)

      assert [record] =
               Enum.filter(records_for(sandbox_id), &(&1.action == :destroy_data_store))

      assert record.result == :success
    end
  end

  describe "attribution is optional at the boundary" do
    @tag subject: "Lagrange.Hosting.DataStore/unattributed-sweep-still-records-operation"
    test "an unattributed sweep still records the operation" do
      # Orphan cleanup finds a database with no registry row, so it has no
      # owner to attribute to. Recording nothing would hide exactly the
      # deletion an auditor cares most about, so the record is written with
      # the attribution that is known.
      sandbox_id = Ash.UUID.generate()

      assert :ok = DataStore.destroy(sandbox_id)

      assert [record] =
               Enum.filter(records_for(sandbox_id), &(&1.action == :destroy_data_store))

      assert record.result == :success
      assert record.owner_ref != nil
    end
  end
end
