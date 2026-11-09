defmodule LagrangeTestKit.KitContainersTest do
  @moduledoc "`deployment/FR-252/S2`: the kit's containers start and answer with their own arguments on the engine `docker` reaches, rootless on a loop host."
  use ExUnit.Case, async: false

  alias LagrangeTestKit.Database
  alias LagrangeTestKit.ObjectStore

  @moduletag :integration_docker

  @tag scenario: "deployment/FR-252/S2"
  test "lagrange-test-pg and lagrange-test-garage start through the kit, tuned, on loopback ports" do
    {:run, run} = Database.open(%{}, "kit_containers")
    on_exit(fn -> Database.close(run) end)
    %{id: name, port: port, conn: conn} = run.server

    for {setting, value} <- [{"fsync", "off"}, {"shared_buffers", "256MB"}] do
      assert %{rows: [[^value]]} = Postgrex.query!(conn, "SHOW #{setting}", []), setting
    end

    host = Jason.decode!(docker!(["inspect", "--format", "{{json .HostConfig}}", name]))
    info = docker!(["info", "--format", "{{.MemTotal}} {{.NCPU}} {{.SecurityOptions}}"])
    [memory | _] = String.split(info)
    sizes = Database.sizes(false, String.to_integer(memory))
    IO.puts("docker info: #{info}; kit sizing: #{inspect(sizes)}")

    assert host["Tmpfs"]["/var/lib/postgresql"] == "rw,size=#{sizes.tmpfs}"
    assert host["ShmSize"] == 256 * 1024 * 1024
    assert docker!(["port", name, "5432/tcp"]) =~ ~r/\A127\.0\.0\.1:#{port}$/m

    if pg_isready = System.find_executable("pg_isready") do
      assert {_, 0} = System.cmd(pg_isready, ["-h", "127.0.0.1", "-p", "#{port}"])
    end

    env = ObjectStore.container(%{})
    assert "http://127.0.0.1:" <> s3 = env["LAGRANGE_OBJECTS_ENDPOINT"]
    assert docker!(["port", "lagrange-test-garage", "3900/tcp"]) =~ ~r/\A127\.0\.0\.1:#{s3}$/m
    {:ok, _} = Application.ensure_all_started(:inets)

    assert {:ok, {{_, status, _}, _, _}} =
             :httpc.request(:get, {~c"http://127.0.0.1:#{s3}/", []}, [timeout: 5_000], [])

    assert status in 200..499
  end

  defp docker!(args) do
    {out, 0} = System.cmd("docker", args, stderr_to_stdout: true)
    String.trim(out)
  end
end
