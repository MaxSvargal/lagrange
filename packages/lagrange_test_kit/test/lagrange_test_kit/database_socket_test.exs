defmodule LagrangeTestKit.DatabaseSocketTest do
  @moduledoc "`testing/FR-9172`: a run reaches its test server through the server's Unix socket."
  use ExUnit.Case, async: true

  alias LagrangeTestKit.Database

  @sizes %{tmpfs: 1024 * 1024 * 1024, shm: "256m"}

  @tag scenario: "testing/FR-9172/S1"
  test "a server mounts its socket directory from the host, and the run URL names the socket" do
    args = Database.server_args("pg", [], 5432, @sizes)

    case :os.type() do
      {:unix, :linux} ->
        dir = Database.socket_dir("pg")
        assert Path.basename(dir) == "pg"
        assert ["-v", "#{dir}:/var/run/postgresql"] in Enum.chunk_every(args, 2, 1)

      _ ->
        assert Database.socket_dir("pg") == nil
        refute Enum.any?(args, &String.ends_with?(&1, ":/var/run/postgresql"))
    end

    socket = "/run/user/1000/lagrange-test-pg/pg/.s.PGSQL.5432"
    url = "ecto://postgres:postgres@localhost:5555/db?" <> URI.encode_query(socket: socket)
    assert Database.socket_opts(URI.parse(url)) == [socket: socket]
    assert Database.socket_opts(URI.parse("ecto://postgres:postgres@localhost:5555/db")) == []
  end
end
