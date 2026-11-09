defmodule Lagrange.Hosting.StoreSnapshotsTest do
  @moduledoc """
  `Lagrange.Hosting.StoreSnapshots` against a real tenant store
  (`sandbox/FR-227` – `FR-230`).

  Real `pg_dump`, real `pg_restore`, a real store created by
  `Lagrange.Hosting.DataStore.create/2` and reached with its own scoped role --
  the same credential a publish holds. A capture simulated here would prove
  nothing about the one thing this change exists for: that the bytes on disk
  put a store back.

  `DataCase` for the reason `Axonn.Hosting.CredentialProbeTest` gives: the
  ledger rows and `DataStore`'s audit rows go through `Lagrange.Platform.TestRepo`.
  """
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Hosting.Credentials.Credential
  alias Lagrange.Hosting.DataStore
  alias Lagrange.Hosting.StoreSnapshot
  alias Lagrange.Hosting.StoreSnapshots

  # `CREATE DATABASE` / `CREATE ROLE` live in the cluster, not in this run's
  # database -- see `Axonn.Hosting.CredentialProbeTest`.
  @moduletag :machine_global
  @moduletag shares: [:pg_cluster]

  setup %{tmp_dir: root} do
    with_config(:lagrange_hosting, [{StoreSnapshot, root: root, depth: 2}])

    sandbox_id = Ecto.UUID.generate()
    {:ok, store} = DataStore.create(sandbox_id)

    on_exit(fn ->
      DataStore.destroy(sandbox_id)
    end)

    credential = %Credential{
      host: "localhost",
      host_from_sandbox: "localhost",
      port: 5432,
      database: store.data_store_ref,
      role: store.role,
      secret: store.secret
    }

    %{
      root: root,
      sandbox_id: sandbox_id,
      credential: credential,
      environment_ref: Ecto.UUID.generate()
    }
  end

  defp sql!(credential, statement) do
    {:ok, conn} = DataStore.connect_as(credential.role, credential.secret, credential.database)

    try do
      {:ok, result} = DataStore.query(conn, statement)
      result
    after
      DataStore.close(conn)
    end
  end

  defp tables(credential) do
    sql!(
      credential,
      "SELECT tablename FROM pg_tables WHERE schemaname = 'public' ORDER BY tablename"
    ).rows
    |> List.flatten()
  end

  defp capture(ctx, reason \\ :pre_migrate) do
    StoreSnapshots.capture(%{
      environment_ref: ctx.environment_ref,
      sandbox_ref: ctx.sandbox_id,
      credential: ctx.credential,
      reason: reason
    })
  end

  describe "capture (sandbox/FR-227/S1, FR-228/S1)" do
    @tag subject: "Lagrange.Hosting.StoreSnapshots/writes-dump-completes-row-size-digest"
    test "writes the dump and completes the row with its size and digest", ctx do
      sql!(ctx.credential, "CREATE TABLE notes (id int PRIMARY KEY, body text)")
      sql!(ctx.credential, "INSERT INTO notes VALUES (1, 'kept')")

      assert {:ok, row} = capture(ctx)
      assert row.state == :completed
      assert row.store == ctx.credential.database

      file = StoreSnapshot.file(row)
      assert String.starts_with?(file, ctx.root)
      assert File.stat!(file).size == row.size_bytes
      assert row.sha256 == :crypto.hash(:sha256, File.read!(file)) |> Base.encode16(case: :lower)
      refute File.exists?(file <> ".partial")
    end

    @tag subject: "Lagrange.Hosting.StoreSnapshots/capture-cannot-reach-store-fails-row-names"
    test "a capture that cannot reach the store fails its row and names why", ctx do
      bad = %{ctx | credential: %{ctx.credential | secret: "not-the-secret"}}

      assert {:error, {:snapshot, id, message}} = capture(bad)
      assert is_binary(id)
      assert message =~ ~r/password|authentication|unreachable/i

      assert {:ok, row} = Ash.get(StoreSnapshot, id, action: :lookup, authorize?: false)
      assert row.state == :failed
      refute File.exists?(StoreSnapshot.file(row))
    end
  end

  describe "restore" do
    @tag subject: "Lagrange.Hosting.StoreSnapshots/puts-data-back-drops-what-was-created"
    test "puts the data back and drops what was created after the capture", ctx do
      sql!(ctx.credential, "CREATE TABLE notes (id int PRIMARY KEY, body text)")
      sql!(ctx.credential, "INSERT INTO notes VALUES (1, 'kept')")
      {:ok, snapshot} = capture(ctx)

      # What a bad migration does: destroys data and adds schema.
      sql!(ctx.credential, "DELETE FROM notes")
      sql!(ctx.credential, "ALTER TABLE notes ADD COLUMN extra text")
      sql!(ctx.credential, "CREATE TABLE migration_debris (id serial PRIMARY KEY)")

      assert {:ok, %{restored: restored, previous: previous}} =
               StoreSnapshots.restore(snapshot.id, credential: ctx.credential)

      assert restored.id == snapshot.id
      assert previous.reason == :pre_restore and previous.state == :completed

      assert tables(ctx.credential) == ["notes"]
      assert sql!(ctx.credential, "SELECT id, body FROM notes").rows == [[1, "kept"]]

      columns =
        sql!(
          ctx.credential,
          "SELECT column_name FROM information_schema.columns " <>
            "WHERE table_name = 'notes' ORDER BY ordinal_position"
        ).rows

      assert columns == [["id"], ["body"]]
    end

    @tag subject:
           "Lagrange.Hosting.StoreSnapshots/pre-restore-capture-makes-restore-itself-undoable"
    test "the pre-restore capture makes the restore itself undoable", ctx do
      sql!(ctx.credential, "CREATE TABLE notes (id int)")
      {:ok, first} = capture(ctx)
      sql!(ctx.credential, "CREATE TABLE later (id int)")

      {:ok, %{previous: previous}} = StoreSnapshots.restore(first.id, credential: ctx.credential)
      assert tables(ctx.credential) == ["notes"]

      {:ok, _} = StoreSnapshots.restore(previous.id, credential: ctx.credential)
      assert tables(ctx.credential) == ["later", "notes"]
    end
  end

  describe "an incomplete capture is not restorable" do
    @tag subject: "Lagrange.Hosting.StoreSnapshots/capturing-row-refused-store-untouched"
    test "a capturing row is refused and the store is untouched", ctx do
      sql!(ctx.credential, "CREATE TABLE notes (id int)")

      {:ok, row} =
        Ash.create(
          StoreSnapshot,
          %{
            environment_ref: ctx.environment_ref,
            sandbox_ref: ctx.sandbox_id,
            store: ctx.credential.database,
            reason: :pre_migrate
          },
          action: :begin,
          authorize?: false
        )

      assert {:error, {:not_restorable, id, message}} =
               StoreSnapshots.restore(row.id, credential: ctx.credential)

      assert id == row.id
      assert message =~ "capturing"
      assert tables(ctx.credential) == ["notes"]
    end

    @tag subject: "Lagrange.Hosting.StoreSnapshots/failed-row-refused"
    test "a failed row is refused", ctx do
      bad = %{ctx | credential: %{ctx.credential | secret: "not-the-secret"}}
      {:error, {:snapshot, id, _}} = capture(bad)

      assert {:error, {:not_restorable, ^id, message}} =
               StoreSnapshots.restore(id, credential: ctx.credential)

      assert message =~ "failed"
    end

    @tag subject:
           "Lagrange.Hosting.StoreSnapshots/file-longer-matches-row-refused-before-anything"
    test "a file that no longer matches its row is refused before anything is written", ctx do
      sql!(ctx.credential, "CREATE TABLE notes (id int)")
      {:ok, snapshot} = capture(ctx)
      sql!(ctx.credential, "CREATE TABLE later (id int)")

      File.write!(StoreSnapshot.file(snapshot), "garbage", [:append])

      assert {:error, {:dump_altered, _}} =
               StoreSnapshots.restore(snapshot.id, credential: ctx.credential)

      assert tables(ctx.credential) == ["later", "notes"]
    end

    @tag subject: "Lagrange.Hosting.StoreSnapshots/file-gone-refused"
    test "a file that is gone is refused", ctx do
      {:ok, snapshot} = capture(ctx)
      File.rm!(StoreSnapshot.file(snapshot))

      assert {:error, {:dump_missing, _}} =
               StoreSnapshots.restore(snapshot.id, credential: ctx.credential)
    end
  end

  describe "retention" do
    @tag subject:
           "Lagrange.Hosting.StoreSnapshots/keeps-newest-depth-completed-captures-reaps-rest"
    test "keeps the newest `depth` completed captures and reaps the rest", ctx do
      rows = for _ <- 1..4, do: elem(capture(ctx), 1)
      [oldest, second, third, newest] = rows

      assert {:ok, %{reaped: 2, failed: 0}} = StoreSnapshots.reap()

      for row <- [oldest, second] do
        {:ok, reread} = Ash.get(StoreSnapshot, row.id, action: :lookup, authorize?: false)
        assert reread.state == :reaped
        refute File.exists?(StoreSnapshot.file(row))
      end

      for row <- [third, newest] do
        {:ok, reread} = Ash.get(StoreSnapshot, row.id, action: :lookup, authorize?: false)
        assert reread.state == :completed
        assert File.exists?(StoreSnapshot.file(row))
      end
    end

    @tag subject:
           "Lagrange.Hosting.StoreSnapshots/counts-per-environment-so-busy-environment-never"
    test "counts per environment, so one busy environment never reaps another's", ctx do
      {:ok, lone} = capture(ctx)
      other = %{ctx | environment_ref: Ecto.UUID.generate()}
      for _ <- 1..3, do: {:ok, _} = capture(other)

      assert {:ok, %{reaped: 1}} = StoreSnapshots.reap()

      {:ok, reread} = Ash.get(StoreSnapshot, lone.id, action: :lookup, authorize?: false)
      assert reread.state == :completed
    end

    @tag subject: "Lagrange.Hosting.StoreSnapshots/reaps-failed-captures-their-partial-files"
    test "reaps failed captures and their partial files", ctx do
      bad = %{ctx | credential: %{ctx.credential | secret: "not-the-secret"}}
      {:error, {:snapshot, id, _}} = capture(bad)
      {:ok, row} = Ash.get(StoreSnapshot, id, action: :lookup, authorize?: false)
      partial = StoreSnapshot.file(row) <> ".partial"
      File.mkdir_p!(Path.dirname(partial))
      File.write!(partial, "half")

      assert {:ok, %{reaped: 1}} = StoreSnapshots.reap()
      refute File.exists?(partial)
    end

    @tag subject: "Lagrange.Hosting.StoreSnapshots/leaves-capture-may-still-running"
    test "leaves a capture that may still be running", ctx do
      {:ok, row} =
        Ash.create(
          StoreSnapshot,
          %{
            environment_ref: ctx.environment_ref,
            sandbox_ref: ctx.sandbox_id,
            store: ctx.credential.database,
            reason: :pre_migrate
          },
          action: :begin,
          authorize?: false
        )

      assert {:ok, %{reaped: 0}} = StoreSnapshots.reap()
      {:ok, reread} = Ash.get(StoreSnapshot, row.id, action: :lookup, authorize?: false)
      assert reread.state == :capturing
    end
  end
end
