defmodule Lagrange.Hosting.StoreRewindTest do
  @moduledoc """
  A store's chosen tables rewind to a snapshot (`hosting/FR-1957`), held and
  outside a transaction (`hosting/FR-1959`), on a real tenant store.
  """
  # protects: hosting/FR-1957, hosting/FR-1959
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Hosting.Credentials.Credential
  alias Lagrange.Hosting.DataStore
  alias Lagrange.Hosting.StoreSnapshot
  alias Lagrange.Hosting.StoreSnapshots
  alias Lagrange.Hosting.WriteHold

  @moduletag :machine_global
  @moduletag shares: [:pg_cluster]

  setup %{tmp_dir: root} do
    with_config(:lagrange_hosting, [{StoreSnapshot, root: root, depth: 5}])

    sandbox_id = Ecto.UUID.generate()
    {:ok, store} = DataStore.create(sandbox_id)
    on_exit(fn -> DataStore.destroy(sandbox_id) end)

    credential = %Credential{
      host: "localhost",
      host_from_sandbox: "localhost",
      port: 5432,
      database: store.data_store_ref,
      role: store.role,
      secret: store.secret
    }

    ctx = %{credential: credential, sandbox_id: sandbox_id, environment_ref: Ecto.UUID.generate()}

    sql!(ctx, "CREATE TABLE task (id text PRIMARY KEY, title text NOT NULL)")
    sql!(ctx, "CREATE TABLE oban_jobs (id bigserial PRIMARY KEY, worker text)")
    sql!(ctx, "INSERT INTO task VALUES ('a', 'first'), ('b', 'second')")

    {:ok, snapshot} =
      StoreSnapshots.capture(%{
        environment_ref: ctx.environment_ref,
        sandbox_ref: sandbox_id,
        credential: credential,
        reason: :manual
      })

    sql!(ctx, "UPDATE task SET title = 'changed' WHERE id = 'a'")
    sql!(ctx, "DELETE FROM task WHERE id = 'b'")
    sql!(ctx, "INSERT INTO task VALUES ('c', 'third')")
    sql!(ctx, "INSERT INTO oban_jobs (worker) VALUES ('later')")

    Map.put(ctx, :snapshot, snapshot)
  end

  defp sql!(ctx, statement) do
    c = ctx.credential
    {:ok, conn} = DataStore.connect_as(c.role, c.secret, c.database)

    try do
      {:ok, result} = DataStore.query(conn, statement)
      result.rows
    after
      DataStore.close(conn)
    end
  end

  defp rewind(ctx) do
    StoreSnapshots.rewind(ctx.snapshot.id,
      tables: ["task"],
      credential: ctx.credential,
      hold: ctx.environment_ref
    )
  end

  defp held(ctx) do
    {:ok, _} = WriteHold.hold(ctx.environment_ref, held_by: "test", reason: "rewind")
    on_exit(fn -> WriteHold.release(ctx.environment_ref) end)
    ctx
  end

  defp scratch(ctx) do
    sql!(ctx, "SELECT datname FROM pg_database WHERE datname LIKE '#{ctx.credential.database}_%'")
  end

  @tag scenario: "hosting/FR-1957/S1"
  test "hosting/FR-1957/S1 inserts, updates and deletes come back", ctx do
    ctx = held(ctx)

    assert {:ok, %{changes: changes, previous: previous}} = rewind(ctx)
    assert previous.reason == :pre_restore

    assert sql!(ctx, "SELECT id, title FROM task ORDER BY id") == [
             ["a", "first"],
             ["b", "second"]
           ]

    assert Enum.sort_by(changes, & &1.key["id"]) == [
             %{
               table: "task",
               op: :update,
               key: %{"id" => "a"},
               before: %{"id" => "a", "title" => "first"},
               after: %{"id" => "a", "title" => "changed"}
             },
             %{
               table: "task",
               op: :delete,
               key: %{"id" => "b"},
               before: %{"id" => "b", "title" => "second"},
               after: nil
             },
             %{
               table: "task",
               op: :insert,
               key: %{"id" => "c"},
               before: nil,
               after: %{"id" => "c", "title" => "third"}
             }
           ]

    assert scratch(ctx) == []
  end

  @tag scenario: "hosting/FR-1957/S2"
  test "hosting/FR-1957/S2 tables not named stay", ctx do
    ctx = held(ctx)

    assert {:ok, _} = rewind(ctx)
    assert sql!(ctx, "SELECT worker FROM oban_jobs") == [["later"]]
  end

  @tag scenario: "hosting/FR-1957/S3"
  test "hosting/FR-1957/S3 a failure changes nothing", ctx do
    ctx = held(ctx)
    File.write!(StoreSnapshot.file(ctx.snapshot), "garbage", [:append])

    assert {:error, {:dump_altered, _}} = rewind(ctx)

    assert sql!(ctx, "SELECT id, title FROM task ORDER BY id") == [
             ["a", "changed"],
             ["c", "third"]
           ]

    assert scratch(ctx) == []
  end

  test "a table without a primary key is refused before anything is restored", ctx do
    ctx = held(ctx)
    sql!(ctx, "CREATE TABLE note (body text)")

    assert {:error, {:no_primary_key, "note"}} =
             StoreSnapshots.rewind(ctx.snapshot.id,
               tables: ["task", "note"],
               credential: ctx.credential,
               hold: ctx.environment_ref
             )

    assert sql!(ctx, "SELECT id FROM task ORDER BY id") == [["a"], ["c"]]
  end

  test "an environment that is not held is refused", ctx do
    assert rewind(ctx) == {:error, :not_held}
    assert sql!(ctx, "SELECT id FROM task ORDER BY id") == [["a"], ["c"]]
  end

  @tag scenario: "hosting/FR-1959/S1"
  test "hosting/FR-1959/S1 a rewind inside a transaction is refused", ctx do
    ctx = held(ctx)

    assert {:ok, {:error, :in_transaction}} =
             Lagrange.Resource.repo().transaction(fn -> rewind(ctx) end)

    assert sql!(ctx, "SELECT id FROM task ORDER BY id") == [["a"], ["c"]]
  end
end
