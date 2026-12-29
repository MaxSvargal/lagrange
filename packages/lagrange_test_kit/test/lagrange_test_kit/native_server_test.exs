defmodule LagrangeTestKit.NativeServerTest do
  # protects: testing/FR-12209
  use ExUnit.Case, async: true

  alias LagrangeTestKit.{Database, NativeServer}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @bin NativeServer.bin(Database.image())
  @installed if @bin,
               do: [],
               else: [skip: "PostgreSQL of the pinned major version is not installed"]

  defp without_docker(dir) do
    File.write!(Path.join(dir, "docker"), "#!/bin/sh\nexit 1\n")
    File.chmod!(Path.join(dir, "docker"), 0o755)

    path = dir <> ":" <> System.get_env("PATH")

    fn body ->
      script = """
      {:ok, _} = Application.ensure_all_started(:postgrex)
      alias LagrangeTestKit.Database
      #{body}
      """

      System.cmd("elixir", Enum.flat_map(:code.get_path(), &["-pa", "#{&1}"]) ++ ["-e", script],
        env:
          Gatehouse.Tests.ChildEnv.env([
            {"PATH", path},
            {"TMPDIR", dir},
            {"DATABASE_URL", nil},
            {"LAGRANGE_DB_HOST", nil}
          ]),
        stderr_to_stdout: true
      )
    end
  end

  defp server(dir), do: dir |> Path.join("lagrange-test-pg-*") |> Path.wildcard() |> hd()

  defp wait_gone(dir, left \\ 200) do
    if File.exists?(dir) and left > 0 do
      Process.sleep(50)
      wait_gone(dir, left - 1)
    else
      refute File.exists?(dir)
    end
  end

  @tag @installed
  @tag scenario: "testing/FR-12209/S1"
  test "two runs share one installed server that keeps UTC", %{tmp_dir: dir} do
    {out, status} =
      without_docker(dir).("""
      {:run, one} = Database.open(%{}, "one")
      {:run, two} = Database.open(%{}, "two")
      %{rows: [[zone]]} = Postgrex.query!(two.server.conn, "SHOW timezone", [])
      true = one.server.port == two.server.port and one.database != two.database
      IO.puts("zone " <> zone)
      """)

    root = server(dir)
    on_exit(fn -> stop_shared(root) end)
    assert status == 0, out
    assert out =~ "zone UTC"
    assert {:ok, _} = NativeServer.shared(root)
  end

  @tag @installed
  @tag scenario: "testing/FR-12209/S2"
  test "an idle server stops and removes its directory", %{tmp_dir: dir} do
    server = NativeServer.start_shared(@bin, [], root: dir, idle: 3, step: "0.3")
    {:ok, conn} = Database.connect(server.port)
    Process.sleep(2_000)
    assert File.exists?(server.dir), "it stopped while a client was connected"

    GenServer.stop(conn)
    wait_gone(server.dir)
    assert NativeServer.shared(dir) == :error
  end

  @tag @installed
  @tag scenario: "testing/FR-12209/S3"
  test "a run's own server goes with the run", %{tmp_dir: dir} do
    {out, status} =
      without_docker(dir).("""
      {:run, shared} = Database.open(%{}, "shared")
      {:run, own} = Database.open(%{}, "own", own: true)
      true = shared.server.port != own.server.port
      :ok = Database.close(own)
      :error = Database.connect(own.server.port)
      {:ok, _} = Database.connect(shared.server.port)
      """)

    root = server(dir)
    on_exit(fn -> stop_shared(root) end)
    assert status == 0, out
    assert [_shared] = Path.wildcard(Path.join(root, "*-*"))
  end

  @tag scenario: "testing/FR-12209/S4"
  test "binaries of another major version are not used", %{tmp_dir: dir} do
    for name <- ~w(initdb pg_ctl postgres) do
      File.write!(Path.join(dir, name), "#!/bin/sh\necho 'postgres (PostgreSQL) 14.20'\n")
      File.chmod!(Path.join(dir, name), 0o755)
    end

    assert NativeServer.bin("postgres:14", [dir]) == dir
    assert NativeServer.bin("pgvector/pgvector:0.8.7-pg18-trixie@sha256:ab49", [dir]) == nil

    for way <- ["Docker", "PostgreSQL in the major version", "DATABASE_URL"],
        do: assert(Database.unavailable() =~ way)
  end

  defp stop_shared(root) do
    with {:ok, server} <- NativeServer.shared(root), do: NativeServer.stop(@bin, server)
  end
end
