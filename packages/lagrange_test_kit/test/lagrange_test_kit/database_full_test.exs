defmodule LagrangeTestKit.DatabaseFullTest do
  @moduledoc """
  A shared server whose tmpfs is full recovers without a person (`testing/FR-12196`). Every
  case fills a small server of its own name, never the machine's shared one.
  """
  use ExUnit.Case, async: false

  alias LagrangeTestKit.Database

  # protects: a full test server never stops every later run
  @moduletag :integration_docker
  @moduletag :capture_log
  @moduletag timeout: 180_000

  @data "/var/lib/postgresql"
  @sizes %{tmpfs: 300 * 1024 * 1024, shm: "128m"}

  setup do
    name = "lagrange-full-test-#{System.pid()}-#{System.unique_integer([:positive])}"
    on_exit(fn -> Database.remove_server(name) end)
    {:ok, name: name, server: fn -> Database.shared_server(%{}, name, @sizes) end}
  end

  @tag scenario: "testing/FR-12196/S1"
  test "a full server no run is connected to is replaced, and the run gets its database", ctx do
    first = ctx.server.()
    id = container(ctx.name)
    {_, dead} = Database.clone_with_retry(first, "lagrange_tpl_a", build(1), "t", ctx.server)
    GenServer.stop(first.conn)
    fill(ctx.name)
    assert refusal(ctx.name) =~ "No space left on device"

    {server, database} =
      Database.clone_with_retry(ctx.server.(), "lagrange_tpl_a", build(1), "t", ctx.server)

    assert container(ctx.name) != id
    assert database in databases(server)
    refute dead in databases(server)
    GenServer.stop(server.conn)
  end

  @tag scenario: "testing/FR-12196/S2"
  test "a full server a run is connected to stays until that run ends", ctx do
    live = ctx.server.()
    id = container(ctx.name)

    {_, database} =
      Database.clone_with_retry(live, "lagrange_tpl_a", build(1), "t", ctx.server)

    fill(ctx.name)
    assert refusal(ctx.name) =~ "No space left on device"
    assert Database.clients(id) == 1

    next = Task.async(ctx.server)
    ref = next.ref
    refute_receive {^ref, _}, 5_000
    assert container(ctx.name) == id
    assert database in databases(live)

    GenServer.stop(live.conn)
    server = Task.await(next, 60_000)
    assert container(ctx.name) != id
    GenServer.stop(server.conn)
  end

  @tag scenario: "testing/FR-12196/S3"
  test "templates give way to the clones of a run whose template is built", ctx do
    for i <- 1..12 do
      template = "lagrange_tpl_#{10 + i}"
      run = Database.clone_with_retry(ctx.server.(), template, build(12), "t", ctx.server)
      close(run)
    end

    runs =
      for _ <- 1..4 do
        Database.clone_with_retry(ctx.server.(), "lagrange_tpl_22", nil, "t", ctx.server)
      end

    {server, _} = hd(runs)
    names = databases(server)
    assert Enum.all?(runs, fn {_, database} -> database in names end)
    assert "lagrange_tpl_22" in names
    Enum.each(runs, &close/1)
  end

  defp close({server, database}), do: Database.close(%{server: server, database: database})

  defp build(megabytes) do
    fn url ->
      %URI{port: port, path: "/" <> database} = URI.parse(url)
      {:ok, conn} = Database.connect(port)
      Postgrex.query!(conn, ~s(CREATE DATABASE "#{database}"), [])
      GenServer.stop(conn)

      {:ok, conn} =
        Postgrex.start_link(
          hostname: "localhost",
          port: port,
          username: "postgres",
          password: "postgres",
          database: database
        )

      Postgrex.query!(
        conn,
        "CREATE TABLE t AS SELECT repeat('x', 1000) FROM generate_series(1, $1::int)",
        [megabytes * 900]
      )

      GenServer.stop(conn)
    end
  end

  # The init files go as a crash recovery removes them; the next connection writes them again.
  defp fill(name) do
    docker(name, [
      "sh",
      "-c",
      "find #{@data} -name 'pg_internal.init*' -delete; cat /dev/zero > #{@data}/filler; true"
    ])
  end

  defp refusal(name), do: docker(name, ["psql", "-U", "postgres", "-tAc", "SELECT 1"])

  defp docker(name, args) do
    {out, _} = System.cmd("docker", ["exec", name | args], stderr_to_stdout: true)
    out
  end

  defp container(name) do
    {id, 0} = System.cmd("docker", ["inspect", "--format", "{{.Id}}", name])
    String.trim(id)
  end

  defp databases(server),
    do: List.flatten(Postgrex.query!(server.conn, "SELECT datname FROM pg_database", []).rows)
end
