defmodule LagrangeTestKit.DatabaseTemplateLostTest do
  # protects: testing/FR-12200 a template build that lost its database is built once more
  # by the same run. On a small server of the test's own name, never the shared one.
  use ExUnit.Case, async: false

  alias LagrangeTestKit.Database

  @moduletag :integration_docker
  @moduletag :capture_log
  @moduletag timeout: 180_000

  setup do
    name = "lagrange-lost-test-#{System.pid()}-#{System.unique_integer([:positive])}"
    on_exit(fn -> Database.remove_server(name) end)
    sizes = %{tmpfs: 300 * 1024 * 1024, shm: "128m"}

    {:ok,
     server: fn -> Database.shared_server(%{}, name, sizes) end, builds: :counters.new(1, [])}
  end

  # Loses its connection on the first `losses` builds, then builds an empty template.
  defp build(ctx, losses) do
    fn url ->
      :counters.add(ctx.builds, 1, 1)

      if :counters.get(ctx.builds, 1) <= losses,
        do: raise(MatchError, term: {:error, %DBConnection.ConnectionError{message: "closed"}})

      %URI{port: port, path: "/" <> database} = URI.parse(url)
      {:ok, conn} = Database.connect(port)
      Postgrex.query!(conn, ~s(CREATE DATABASE "#{database}"), [])
      GenServer.stop(conn)
    end
  end

  @tag scenario: "testing/FR-12200/S4"
  test "one loss is built again and the run gets its database", ctx do
    {server, _database} =
      Database.clone_with_retry(ctx.server.(), "lagrange_tpl_a", build(ctx, 1), "t", ctx.server)

    assert :counters.get(ctx.builds, 1) == 2
    GenServer.stop(server.conn)
  end

  @tag scenario: "testing/FR-12200/S4"
  test "a second loss ends the run as the seat's", ctx do
    error =
      assert_raise DBConnection.ConnectionError, fn ->
        Database.clone_with_retry(ctx.server.(), "lagrange_tpl_a", build(ctx, 2), "t", ctx.server)
      end

    assert error.message =~ "the test template build lost its database"
    assert :counters.get(ctx.builds, 1) == 2
  end
end
