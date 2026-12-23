defmodule LagrangeTestKit.DatabasePoolTest do
  @moduledoc "`testing/FR-1498`: test database servers stay warm on a gate host."
  use ExUnit.Case, async: false

  alias LagrangeTestKit.Database

  @sizes %{tmpfs: 1024 * 1024 * 1024, shm: "256m"}

  defp entrypoint(args), do: Enum.find(args, &String.contains?(&1, "docker-entrypoint.sh"))

  describe "the shared server's idle watch" do
    @tag scenario: "testing/FR-1498/S2"
    test "idle minutes of 0 keep the shared server up" do
      shared = [{"lagrange.test.server", "1"}]

      args =
        Database.server_args("pg", shared, 5432, @sizes, %{"LAGRANGE_TEST_PG_IDLE_MINUTES" => "0"})

      refute entrypoint(args) =~ "postgres: "
      refute entrypoint(args) =~ "kill -INT 1"

      assert entrypoint(
               Database.server_args("pg", shared, 5432, @sizes, %{
                 "LAGRANGE_TEST_PG_IDLE_MINUTES" => nil
               })
             ) =~ "-ge 30"

      assert entrypoint(
               Database.server_args("pg", shared, 5432, @sizes, %{
                 "LAGRANGE_TEST_PG_IDLE_MINUTES" => "45"
               })
             ) =~ "-ge 45"
    end

    test "a pooled server still expires after 30 idle minutes" do
      args =
        Database.server_args("pg", [{"lagrange.test.server", "pool"}], 5432, @sizes, %{
          "LAGRANGE_TEST_PG_IDLE_MINUTES" => "0"
        })

      assert entrypoint(args) =~ "-ge 30"
    end

    @tag scenario: "testing/FR-12196/S4"
    test "counts the runs without asking the server, which refuses when it is full" do
      watch =
        entrypoint(Database.server_args("pg", [{"lagrange.test.server", "pool"}], 5432, @sizes))

      refute watch =~ "psql"
      assert watch =~ "/proc/[0-9]*/cmdline"
    end
  end

  describe "an own server" do
    @describetag :integration_docker

    setup do
      account = "lagrange-pool-test-#{System.unique_integer([:positive])}"
      dir = Path.join(System.tmp_dir!(), account)
      File.mkdir_p!(dir)
      file = Path.join(dir, "template.sql")
      File.write!(file, account)

      on_exit(fn ->
        File.rm_rf(dir)

        for id <- containers(account), do: Database.remove_server(id)
      end)

      test = self()

      build = fn url ->
        send(test, :built)
        %URI{port: port, path: "/" <> database} = URI.parse(url)
        {:ok, conn} = Database.connect(port)
        Postgrex.query!(conn, ~s(CREATE DATABASE "#{database}"), [])
        GenServer.stop(conn)
      end

      env = %{"USER" => account, "LAGRANGE_TEST_SERVER_POOL" => "1"}

      {:ok,
       account: account,
       open: fn -> Database.open(env, "pool", own: true, template: [file], build: build) end}
    end

    @tag scenario: "testing/FR-1498/S1"
    test "the next own-server run reuses the pooled server and its template", ctx do
      {:run, first} = ctx.open.()
      assert_received :built
      :ok = Database.close(first)
      assert containers(ctx.account) == [first.server.id]

      {:run, second} = ctx.open.()
      refute_received :built
      assert second.server.id == first.server.id
      assert second.server.port == first.server.port
      assert containers(ctx.account) == [first.server.id]

      {:run, third} = ctx.open.()
      assert third.server.id != second.server.id
      assert length(containers(ctx.account)) == 2

      :ok = Database.close(second)
      :ok = Database.close(third)
      assert containers(ctx.account) == [third.server.id]
    end
  end

  defp containers(account) do
    {out, 0} =
      System.cmd("docker", [
        "ps",
        "-a",
        "--filter",
        "label=lagrange.test.account=#{account}",
        "--format",
        "{{.Names}}"
      ])

    String.split(out, "\n", trim: true)
  end
end
