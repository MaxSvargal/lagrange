defmodule Lagrange.Loop.DatabaseUrlTest do
  # protects: the per-account loop database URL keeps `socket_dir` through
  # Ecto's own parser, so a peer-authenticated account reaches the shared
  # cluster over its unix socket without a password or a TCP host.
  use ExUnit.Case, async: true

  @url "ecto://dev1@localhost/lagrange_loop_dev1?socket_dir=/var/run/postgresql"

  # deployment/FR-249
  test "the socket directory survives URL parsing as the option's value" do
    opts = Ecto.Repo.Supervisor.parse_url(@url)

    assert Keyword.fetch!(opts, :socket_dir) == "/var/run/postgresql"
    assert Keyword.fetch!(opts, :username) == "dev1"
    assert Keyword.fetch!(opts, :database) == "lagrange_loop_dev1"
    refute Keyword.has_key?(opts, :password)
  end
end
