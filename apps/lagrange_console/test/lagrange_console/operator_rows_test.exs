# protects: monitoring-console/FR-032 the console's database keeps no operator
defmodule LagrangeConsole.OperatorRowsTest do
  use LagrangeConsoleWeb.ConnCase, async: false

  alias Lagrange.Platform.Release.Database
  alias Lagrange.Platform.TestRepo

  @version 20_261_124_120_000
  @dir Path.expand("../../priv/repo/migrations", __DIR__)
  @operator_tables ~w(operators operator_tokens operator_passkeys operator_passkey_challenges operator_audit_events)

  @tag scenario: "monitoring-console/FR-032/S4"
  test "the migration leaves no operator" do
    operator_with_every_row!()
    Lagrange.Observability.enroll_source!("mac-kept", :workstation, "ops", authorize?: false)

    assert Enum.all?(@operator_tables, &(rows(&1) > 0))
    others = Map.new(other_tables(), &{&1, rows(&1)})

    Ecto.Adapters.SQL.Sandbox.mode(TestRepo, {:shared, self()})
    sql!("DELETE FROM schema_migrations WHERE version = $1", [@version])
    Ecto.Migrator.run(TestRepo, [@dir], :up, all: true, log: false, migration_lock: false)

    assert Map.new(@operator_tables, &{&1, rows(&1)}) == Map.new(@operator_tables, &{&1, 0})
    assert Map.new(other_tables(), &{&1, rows(&1)}) == others
    assert others["observability_sources"] > 0
  end

  @tag scenario: "monitoring-console/FR-032/S4"
  @tag timeout: 600_000
  test "a fresh database migrates with the five tables present and empty" do
    repo = TestRepo.config()
    superuser = Database.superuser_config(repo, default: "postgres")
    name = "console_operator_rows_#{System.unique_integer([:positive])}"

    admin!(superuser, ~s(CREATE DATABASE "#{name}" OWNER "#{repo[:username]}"))
    on_exit(fn -> admin!(superuser, ~s|DROP DATABASE IF EXISTS "#{name}" WITH (FORCE)|) end)

    here = Keyword.put(superuser, :database, name)

    {:ok, pid} =
      TestRepo.start_link(
        Keyword.merge(here, name: nil, pool: DBConnection.ConnectionPool, pool_size: 2)
      )

    paths = Lagrange.Platform.Migrations.paths(TestRepo) ++ [@dir]

    try do
      Ecto.Migrator.run(TestRepo, paths, :up, all: true, log: false, dynamic_repo: pid)
    after
      Supervisor.stop(pid)
    end

    newest =
      paths
      |> Enum.flat_map(&Path.wildcard(Path.join(&1, "*.exs")))
      |> Enum.map(&(&1 |> Path.basename() |> Integer.parse() |> elem(0)))
      |> Enum.max()

    assert admin!(here, "SELECT max(version) FROM schema_migrations").rows == [[newest]]

    assert admin!(here, "SELECT count(*) FROM schema_migrations WHERE version = #{@version}").rows ==
             [[1]]

    for table <- @operator_tables do
      assert admin!(here, "SELECT count(*) FROM #{table}").rows == [[0]], "#{table} is not empty"
    end
  end

  defp operator_with_every_row! do
    email = "operator-#{System.unique_integer([:positive])}@example.test"
    {:ok, _line} = Lagrange.Operators.Commands.create(email)
    {:ok, operator} = Lagrange.Operators.get_operator_by_email(email, authorize?: false)
    id = Ecto.UUID.dump!(operator.id)

    sql!(
      "INSERT INTO operator_tokens (jti, subject, expires_at, purpose) VALUES ($1, $2, now() + interval '1 hour', 'user')",
      ["console-#{email}", "operator?id=#{operator.id}"]
    )

    sql!(
      "INSERT INTO operator_passkeys (credential_id, public_key, name, operator_id) VALUES ($1, $2, 'key', $3)",
      [<<1, 2, 3>>, <<4, 5, 6>>, id]
    )

    sql!(
      "INSERT INTO operator_passkey_challenges (challenge, ceremony, operator_id, expires_at) VALUES ($1, 'authentication', $2, now() + interval '5 minutes')",
      [<<7, 8, 9>>, id]
    )

    sql!(
      "INSERT INTO operator_audit_events (action, target_type, operator_id) VALUES ('created', 'operator', $1)",
      [id]
    )
  end

  defp other_tables do
    "SELECT tablename FROM pg_tables WHERE schemaname = 'public' AND tablename <> ALL($1) AND tablename <> 'schema_migrations'"
    |> sql!([@operator_tables])
    |> Map.fetch!(:rows)
    |> List.flatten()
  end

  defp rows(table), do: sql!(~s|SELECT count(*) FROM "#{table}"|, []).rows |> hd() |> hd()

  defp sql!(query, params), do: Ecto.Adapters.SQL.query!(TestRepo, query, params)

  defp admin!(opts, query) do
    {:ok, conn} = Postgrex.start_link(Keyword.delete(opts, :pool))

    try do
      Postgrex.query!(conn, query, [])
    after
      GenServer.stop(conn)
    end
  end
end
