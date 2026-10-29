defmodule Lagrange.Platform.Release.DatabaseTest do
  @moduledoc """
  `own/2` and the ownership half of `verify/1`, which no `deployment` grader
  can fail on.

  The graders' chain always migrates AS the application role, so every table
  it makes is already the application role's and `own/2` has nothing to do --
  a mutant that emptied it survived all of them. The case that needs it is a
  table somebody else created: a migration run as a superuser, which is the
  developer path `mix ecto.setup` used before `lagrange.db.roles` existed and the
  path an operator takes by hand. So this test makes one.

  No `DataCase`: it creates and drops a real database, which is not
  sandbox-transactional; its name is unique to the test.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a superuser-made table is handed to the app role, and verify names it

  alias Lagrange.Platform.Release.Database

  setup do
    repo = Lagrange.Platform.TestRepo.config()
    superuser = Database.superuser_config(repo, default: "postgres")
    name = "platform_release_db_#{System.unique_integer([:positive])}"

    admin!(superuser, ~s(CREATE DATABASE "#{name}" OWNER "#{repo[:username]}"))

    on_exit(fn -> admin!(superuser, ~s|DROP DATABASE IF EXISTS "#{name}" WITH (FORCE)|) end)

    su_here = Keyword.put(superuser, :database, name)
    app_here = repo |> Keyword.put(:database, name) |> Keyword.delete(:pool)

    %{su: su_here, app: app_here, owner: repo[:username]}
  end

  @tag subject: "Lagrange.Platform.Release.Database/own-2-hands-superuser-created"
  test "own/2 hands a superuser-created table and its sequence to the application role",
       %{su: su, owner: owner} do
    admin!(su, "CREATE TABLE stray (id bigserial PRIMARY KEY)")

    assert owners(su) == %{"stray" => "postgres", "stray_id_seq" => "postgres"}

    assert {:ok, _} = Database.own(su, owner)

    assert owners(su) == %{"stray" => owner, "stray_id_seq" => owner}
  end

  @tag subject: "Lagrange.Platform.Release.Database/verify-1-names-relation-application"
  test "verify/1 names a relation the application role does not own, and passes once owned",
       %{su: su, app: app, owner: owner} do
    admin!(su, "CREATE TABLE stray (id bigserial PRIMARY KEY)")
    {:ok, _} = Database.revoke_public(su)

    assert {:error, message} = Database.verify(app)
    assert message =~ "not owned by #{owner}"
    assert message =~ "stray (postgres)"

    {:ok, _} = Database.own(su, owner)

    assert {:ok, _} = Database.verify(app)
  end

  defp owners(su) do
    admin!(
      su,
      """
      SELECT c.relname, pg_get_userbyid(c.relowner)
      FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public' AND c.relkind IN ('r', 'S')
      """
    ).rows
    |> Map.new(fn [rel, owner] -> {rel, owner} end)
  end

  defp admin!(opts, sql) do
    {:ok, conn} = Postgrex.start_link(opts)

    try do
      Postgrex.query!(conn, sql, [])
    after
      GenServer.stop(conn)
    end
  end
end
