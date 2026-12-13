defmodule LagrangeTestKit.RenamedVariablesTest do
  @moduledoc "`testing/FR-292`: a tooling variable has one name, and role setup holds one lock across suites."

  # Sync: node_global -- it holds the server-wide advisory lock every template build takes
  use ExUnit.Case, async: false

  alias LagrangeTestKit.Database

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role_lock_sql "pg_advisory_lock(hashtext('lagrange_test_roles'))"
  @role_unlock_sql "pg_advisory_unlock(hashtext('lagrange_test_roles'))"
  @role_lock_wait :timer.minutes(5)
  @past_default_query_timeout 16_000

  defp port(url), do: URI.parse(url).port

  describe "testing/FR-292/S1" do
    @describetag scenario: "testing/FR-292/S1"

    @tag subject: "testing/FR-292/S1"
    test "the old name alone names no port" do
      env = %{"LAGRANGE_DB_HOST" => "db.example", "AXONN_TEST_DB_PORT" => "6001"}
      assert port(Database.url_for(env, "kit")) == 5432
    end
  end

  describe "testing/FR-292/S2" do
    @describetag scenario: "testing/FR-292/S2"

    @tag subject: "testing/FR-292/S2"
    test "the new name wins over the old" do
      env = %{
        "LAGRANGE_DB_HOST" => "db.example",
        "AXONN_TEST_DB_PORT" => "6001",
        "LAGRANGE_TEST_DB_PORT" => "6002"
      }

      assert port(Database.url_for(env, "kit")) == 6002
    end
  end

  describe "deployment/FR-121/S6" do
    @describetag scenario: "deployment/FR-121/S6"

    @tag subject: "deployment/FR-121/S6"
    test "the new database host wins over the old" do
      env = %{"AXONN_DB_HOST" => "old.example", "LAGRANGE_DB_HOST" => "new.example"}
      assert URI.parse(Database.url_for(env, "kit")).host == "new.example"
    end

    @tag subject: "deployment/FR-121/S6/the-old-database-host-alone-is-not-read"
    test "the old database host alone is not read" do
      refute URI.parse(Database.url_for(%{"AXONN_DB_HOST" => "old.example"}, "kit")).host ==
               "old.example"
    end
  end

  describe "testing/FR-292/S3" do
    @describetag scenario: "testing/FR-292/S3"

    @tag subject: "testing/FR-292/S3"
    test "a role setup waits for another suite's role lock on the same server", %{tmp_dir: dir} do
      if System.get_env("DATABASE_URL"), do: flunk("needs the kit's own test server")

      {:run, run} = Database.open(%{}, "fr292")
      on_exit(fn -> Database.close(run) end)
      {:ok, holder} = Postgrex.start_link(url_opts(run.url))

      lock_roles!(holder)

      file = Path.join(dir, "template")
      File.write!(file, "fr292 #{System.unique_integer([:positive])}")
      parent = self()

      task =
        Task.async(fn ->
          Database.open(%{}, "fr292b",
            template: [file],
            build: fn url ->
              send(parent, :built)
              Postgrex.query!(holder, ~s(CREATE DATABASE "#{database(url)}"), [])
            end
          )
        end)

      refute_receive :built, 500
      unlock_roles!(holder)
      assert_receive :built, 30_000

      {:run, second} = Task.await(task, 60_000)
      Database.close(second)
      drop_template(holder, Database.template_name([file]))
    end
  end

  describe "testing/FR-292/S3 a long wait" do
    @describetag scenario: "testing/FR-292/S3"

    @tag subject: "testing/FR-292/S3"
    test "a role lock wait outlasts the default query timeout" do
      if System.get_env("DATABASE_URL"), do: flunk("needs the kit's own test server")

      {:run, run} = Database.open(%{}, "fr292c")
      on_exit(fn -> Database.close(run) end)
      {:ok, holder} = Postgrex.start_link(url_opts(run.url))
      {:ok, waiter} = Postgrex.start_link(url_opts(run.url))

      lock_roles!(holder)

      releaser =
        Task.async(fn ->
          Process.sleep(@past_default_query_timeout)
          unlock_roles!(holder)
        end)

      lock_roles!(waiter)
      unlock_roles!(waiter)
      Task.await(releaser)
    end
  end

  defp lock_roles!(conn),
    do: Postgrex.query!(conn, "SELECT " <> @role_lock_sql, [], timeout: @role_lock_wait)

  defp unlock_roles!(conn), do: Postgrex.query!(conn, "SELECT " <> @role_unlock_sql, [])

  defp database(url),
    do: url |> URI.parse() |> Map.fetch!(:path) |> String.trim_leading("/")

  defp url_opts(url) do
    %URI{host: host, port: port, userinfo: userinfo} = URI.parse(url)
    [user, pass] = String.split(userinfo, ":")
    [hostname: host, port: port, username: user, password: pass, database: "postgres"]
  end

  defp drop_template(conn, template) do
    Postgrex.query!(conn, ~s(ALTER DATABASE "#{template}" WITH IS_TEMPLATE false), [])
    Postgrex.query!(conn, ~s(DROP DATABASE IF EXISTS "#{template}" WITH \(FORCE\)), [])
  end
end
