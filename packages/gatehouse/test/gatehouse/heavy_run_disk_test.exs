defmodule Gatehouse.HeavyRunDiskTest do
  # Sync: each test holds a loopback port it found by closing a probe.
  use ExUnit.Case, async: false

  alias Gatehouse.GitFixture
  alias Gatehouse.HeavyRun.DockerDisk

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @fixtures Path.expand("../fixtures/docker_df", __DIR__)

  @gate """
  defmodule Gate do
    def steps(_gate) do
      [%Gatehouse.Step{name: "fake", run: fn _ -> File.write!("ran", "") end, fix: {:edit, "x"}}]
    end
  end
  """

  setup %{tmp_dir: dir} do
    # A scratch repository of its own, so git discovery never climbs out of the
    # fixture into the checkout the suite runs in (whose main may lag origin/main).
    GitFixture.repo!(dir, %{"README" => "fixture\n"})

    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :gen_tcp.close(socket)

    env = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(port)},
      {"XDG_STATE_HOME", dir},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_HOST_HEAVY_RUNS", nil}
    ]

    {:ok, env: env, dir: dir}
  end

  defp prepush(context, probe) do
    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:docker_free_bytes, #{probe})
    # The volume's room is the disk floor's (testing/FR-1057), not this test's:
    # the reading stands in, so a host's own free space never refuses the run.
    Gatehouse.Config.put_override(:disk_free_bytes, 1_000_000_000_000)
    Gatehouse.Config.put_override(:root, #{inspect(context.dir)})
    #{@gate}
    Gatehouse.Gates.main(:prepush, gates: Gate)
    """

    code_path = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    System.cmd("elixir", code_path ++ ["-e", script],
      cd: context.dir,
      env: context.env,
      stderr_to_stdout: true
    )
  end

  defp ran?(context), do: File.exists?(Path.join(context.dir, "ran"))

  @tag subject: "testing/FR-945/S1"
  test "testing/FR-945/S1 a full disk refuses before any step", context do
    {output, status} = prepush(context, "{:ok, 807_000_000}")

    assert status != 0
    assert output =~ "807 MB free, below the 3 GB floor"
    assert output =~ "docker system df"
    refute ran?(context)
  end

  @tag subject: "testing/FR-945/S2"
  test "testing/FR-945/S2 enough disk runs the steps", context do
    {output, 0} = prepush(context, "{:ok, 5_000_000_000}")

    refute output =~ "floor"
    assert ran?(context)
  end

  @tag subject: "testing/FR-945/S3"
  test "testing/FR-945/S3 no Docker skips the check and runs the steps", context do
    {output, 0} = prepush(context, ~s|{:error, "no docker executable"}|)

    assert output =~ "Docker disk check skipped: no docker executable"
    assert ran?(context)
  end

  @tag subject: "testing/FR-945/S4"
  test "testing/FR-945/S4 the floor comes from .gatehouse.exs", context do
    File.write!(
      Path.join(context.dir, ".gatehouse.exs"),
      "[heavy_run: [docker_free_floor: 10_000_000_000]]"
    )

    {output, status} = prepush(context, "{:ok, 5_000_000_000}")

    assert status != 0
    assert output =~ "5 GB free, below the 10 GB floor"
    refute ran?(context)

    File.write!(Path.join(context.dir, ".gatehouse.exs"), "[heavy_run: [docker_free_floor: 0]]")
    assert {_, 0} = prepush(context, "{:ok, 0}")
    assert ran?(context)
  end

  describe "df output captured from Docker Desktop" do
    for {file, available} <- [
          {"docker_desktop_busybox.txt", 6_455_376},
          {"docker_desktop_gnu.txt", 6_455_380}
        ] do
      test "#{file} reads the available column",
        do:
          assert(
            DockerDisk.parse(File.read!(Path.join(@fixtures, unquote(file)))) ==
              {:ok, unquote(available) * 1024}
          )
    end

    test "output without a row is unreadable" do
      assert {:error, "unreadable df output" <> _} = DockerDisk.parse("Filesystem 1024-blocks\n")
    end
  end
end
