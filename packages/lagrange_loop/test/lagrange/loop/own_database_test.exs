defmodule Lagrange.Loop.OwnDatabaseTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Database

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A `docker` that records its arguments and the port it was given.
  defp docker(dir) do
    path = Path.join(dir, "docker")
    log = Path.join(dir, "docker.log")

    File.write!(path, """
    #!/bin/sh
    echo "$LAGRANGE_LOOP_DB_PORT $*" >> "$(dirname "$0")/docker.log"
    """)

    File.chmod!(path, 0o755)
    {path, log}
  end

  describe "a workstation with no Postgres" do
    @describetag scenario: "coding-loop/FR-758/S1"

    test "resolves to the loop's own Postgres, and setup starts its compose project",
         %{tmp_dir: tmp} do
      nothing = fn _url -> false end

      assert {:own, "ecto://postgres:postgres@127.0.0.1:54329/lagrange_loop"} =
               resolved = Database.resolve(nil, %{}, nothing)

      {exe, log} = docker(tmp)
      assert {:ok, [line]} = Database.prepare(resolved, %{}, docker: exe)
      assert line =~ "127.0.0.1:54329"

      compose = Application.app_dir(:lagrange_loop, "priv/compose.yaml")

      assert File.read!(log) ==
               "54329 compose -p lagrange-loop -f #{compose} up -d --wait\n"

      text = File.read!(compose)
      assert text =~ ~s("127.0.0.1:${LAGRANGE_LOOP_DB_PORT:-54329}:5432")
      assert text =~ "lagrange-loop-pg18:/var/lib/postgresql"
      # A probe each second only while it starts: later ones would pile up on a busy host.
      assert text =~ "interval: 60s"
      assert text =~ "start_interval: 1s"
    end

    test "names Docker and LAGRANGE_LOOP_DATABASE_URL when Docker is missing" do
      assert {:error, reason} = Database.prepare({:own, "url"}, %{}, docker: nil)
      assert reason =~ "install Docker"
      assert reason =~ "LAGRANGE_LOOP_DATABASE_URL"
    end

    test "the URL and the profile's database come first" do
      env = %{"LAGRANGE_LOOP_DATABASE_URL" => "ecto://a/b"}
      assert {:env, "ecto://a/b"} = Database.resolve("ecto://c/d", env, fn _ -> true end)
      assert {:profile, "ecto://c/d"} = Database.resolve("ecto://c/d", %{}, fn _ -> true end)
    end
  end

  describe "a workstation whose localhost/lagrange_loop holds runs" do
    @describetag scenario: "coding-loop/FR-758/S2"

    test "keeps that database, starts no compose project and names it once", %{tmp_dir: tmp} do
      existing = "ecto://localhost/lagrange_loop"
      assert {:existing, ^existing} = resolved = Database.resolve(nil, %{}, &(&1 == existing))

      {exe, log} = docker(tmp)
      assert {:ok, [line]} = Database.prepare(resolved, %{}, docker: exe)
      assert line =~ existing
      refute File.exists?(log)
    end
  end
end
